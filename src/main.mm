#include <Availability.h>
#include <Foundation/Foundation.h>
#include <Metal/Metal.h>

#include <algorithm>
#include <cstdlib>
#include <format>
#include <iostream>
#include <optional>
#include <string>
#include <vector>

#include "table.h"

static_assert(__has_feature(objc_arc), "ARC must be enabled.");

namespace metalinfo {

namespace {

std::string ToStdString(NSString* str) {
  return str != nil ? std::string(str.UTF8String) : std::string("Unknown");
}

std::string MTLSizeToString(MTLSize size) {
  return std::format("{} x {} x {}", size.width, size.height, size.depth);
}

std::string ToString(MTLReadWriteTextureTier tier) {
  switch (tier) {
    case MTLReadWriteTextureTierNone:
      return "None";
    case MTLReadWriteTextureTier1:
      return "Tier 1";
    case MTLReadWriteTextureTier2:
      return "Tier 2";
  }
  return "Unknown";
}

std::string ToString(MTLArgumentBuffersTier tier) {
  switch (tier) {
    case MTLArgumentBuffersTier1:
      return "Tier 1";
    case MTLArgumentBuffersTier2:
      return "Tier 2";
  }
  return "Unknown";
}

std::string ToString(MTLDeviceLocation location) {
  switch (location) {
    case MTLDeviceLocationBuiltIn:
      return "Built-In";
    case MTLDeviceLocationSlot:
      return "Slot";
    case MTLDeviceLocationExternal:
      return "External";
    case MTLDeviceLocationUnspecified:
      break;
  }
  return "Unspecified";
}

NSUInteger MaxSupportedVRSLayerCount(id<MTLDevice> device) {
  NSUInteger max_layers = 0;
  for (NSUInteger layers = 1; layers <= 64; ++layers) {
    if ([device supportsRasterizationRateMapWithLayerCount:layers]) {
      max_layers = layers;
    }
  }
  return max_layers;
}

NSUInteger MaxSupportedVertexAmplificationCount(id<MTLDevice> device) {
  NSUInteger max_count = 0;
  for (NSUInteger count = 1; count <= 64; ++count) {
    if ([device supportsVertexAmplificationCount:count]) {
      max_count = count;
    }
  }
  return max_count;
}

Table BuildOverviewTable(id<MTLDevice> device,
                         std::optional<uint64_t> default_registry_id,
                         const Style& style) {
  Table table("Device Overview");
  table.SetHeaders({"Property", "Value"});
  table.AddRow({"Name", ToStdString(device.name)});
  table.AddRow({"Registry ID", std::format("{:#x}", device.registryID)});
  table.AddRow({"System Default",
                style.Bool(default_registry_id.has_value() &&
                           device.registryID == *default_registry_id)});
  table.AddRow({"Architecture", device.architecture != nil
                                    ? ToStdString(device.architecture.name)
                                    : std::string("Unknown")});
  table.AddRow({"Location", std::format("{} (#{})", ToString(device.location),
                                        device.locationNumber)});
  table.AddRow({"Unified Memory", style.Bool(device.hasUnifiedMemory)});
  table.AddRow({"Low Power", style.Bool(device.isLowPower)});
  table.AddRow({"Headless", style.Bool(device.isHeadless)});
  table.AddRow({"Removable", style.Bool(device.isRemovable)});
  table.AddRow({"Peer Group ID", std::format("{:#x}", device.peerGroupID)});
  table.AddRow({"Peer Index / Count",
                std::format("{} / {}", device.peerIndex, device.peerCount)});
  return table;
}

Table BuildLimitsTable(id<MTLDevice> device, const Style& style) {
  Table table("Memory & Limits");
  table.SetHeaders({"Property", "Value"});
  table.AddRow({"Recommended Max Working Set Size",
                FormatBytes(device.recommendedMaxWorkingSetSize)});
  table.AddRow(
      {"Current Allocated Size", FormatBytes(device.currentAllocatedSize)});
  table.AddRow({"Max Buffer Length", FormatBytes(device.maxBufferLength)});
  table.AddRow({"Max Threadgroup Memory Length",
                FormatBytes(device.maxThreadgroupMemoryLength)});
  table.AddRow({"Sparse Tile Size (Default)",
                FormatBytes(device.sparseTileSizeInBytes)});
  if (@available(macOS 13.0, *)) {
    const NSUInteger tile16 =
        [device sparseTileSizeInBytesForSparsePageSize:MTLSparsePageSize16];
    const NSUInteger tile64 =
        [device sparseTileSizeInBytesForSparsePageSize:MTLSparsePageSize64];
    const NSUInteger tile256 =
        [device sparseTileSizeInBytesForSparsePageSize:MTLSparsePageSize256];
    table.AddRow(
        {"Sparse Tile Sizes (16/64/256 KiB)",
         std::format("{} / {} / {}", FormatBytesCompact(tile16),
                     FormatBytesCompact(tile64), FormatBytesCompact(tile256))});
  }
  table.AddRow({"Max Threads Per Threadgroup",
                MTLSizeToString(device.maxThreadsPerThreadgroup)});
  table.AddRow({"Max Argument Buffer Sampler Count",
                FormatNumber(device.maxArgumentBufferSamplerCount)});
  table.AddRow({"Max Transfer Rate", FormatByteRate(device.maxTransferRate)});
  const NSUInteger max_vrs = MaxSupportedVRSLayerCount(device);
  table.AddRow({"Max VRS Layer Count",
                max_vrs > 0 ? FormatNumber(max_vrs) : style.Dim("None")});
  const NSUInteger max_amp = MaxSupportedVertexAmplificationCount(device);
  table.AddRow({"Max Vertex Amplification Count",
                max_amp > 0 ? FormatNumber(max_amp) : style.Dim("None")});
  table.AddRow({"Max Concurrent Compilation Tasks",
                FormatNumber(device.maximumConcurrentCompilationTaskCount)});
  table.AddRow({"Maximize Concurrent Compilation",
                style.Bool(device.shouldMaximizeConcurrentCompilation)});
#if defined(MAC_OS_VERSION_26_0) && \
    __MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_VERSION_26_0
  if (@available(macOS 26.0, *)) {
    if ([device respondsToSelector:@selector(queryTimestampFrequency)]) {
      table.AddRow({"GPU Timestamp Frequency",
                    FormatFrequency([device queryTimestampFrequency])});
    }
    if ([device respondsToSelector:@selector(sizeOfCounterHeapEntry:)]) {
      const NSUInteger entry_size =
          [device sizeOfCounterHeapEntry:MTL4CounterHeapTypeTimestamp];
      table.AddRow({"MTL4 Timestamp Heap Entry Size", FormatBytes(entry_size)});
    }
  }
#endif
  return table;
}

Table BuildFeaturesTable(id<MTLDevice> device, const Style& style) {
  Table table("Feature Support");
  table.SetHeaders({"Feature", "Support"});
  table.AddRow(
      {"Read-Write Texture Tier", ToString(device.readWriteTextureSupport)});
  table.AddRow(
      {"Argument Buffers Tier", ToString(device.argumentBuffersSupport)});
  table.AddSeparator();
  table.AddRow({"Depth24Stencil8 Pixel Format",
                style.Bool(device.isDepth24Stencil8PixelFormatSupported)});
  table.AddRow({"32-Bit Float Filtering",
                style.Bool(device.supports32BitFloatFiltering)});
  table.AddRow({"32-Bit MSAA", style.Bool(device.supports32BitMSAA)});
  table.AddRow(
      {"Query Texture LOD", style.Bool(device.supportsQueryTextureLOD)});
  table.AddRow({"BC Texture Compression",
                style.Bool(device.supportsBCTextureCompression)});
  table.AddRow({"Pull Model Interpolation",
                style.Bool(device.supportsPullModelInterpolation)});
  table.AddRow({"Raster Order Groups",
                style.Bool(device.areRasterOrderGroupsSupported)});
  table.AddRow({"Barycentric Coordinates",
                style.Bool(device.areBarycentricCoordsSupported)});
  table.AddRow({"Shader Barycentric Coordinates",
                style.Bool(device.supportsShaderBarycentricCoordinates)});
  table.AddRow({"Programmable Sample Positions",
                style.Bool(device.areProgrammableSamplePositionsSupported)});
#if defined(MAC_OS_VERSION_26_4) && \
    __MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_VERSION_26_4
  if (@available(macOS 26.4, *)) {
    if ([device respondsToSelector:@selector(supportsPlacementSparse)]) {
      table.AddRow({"Placement Sparse Resources",
                    style.Bool(device.supportsPlacementSparse)});
    }
  }
#endif
  table.AddSeparator();
  table.AddRow(
      {"Function Pointers", style.Bool(device.supportsFunctionPointers)});
  table.AddRow({"Function Pointers From Render",
                style.Bool(device.supportsFunctionPointersFromRender)});
  table.AddRow(
      {"Dynamic Libraries", style.Bool(device.supportsDynamicLibraries)});
  table.AddRow({"Render Dynamic Libraries",
                style.Bool(device.supportsRenderDynamicLibraries)});
  table.AddSeparator();
  table.AddRow({"Raytracing", style.Bool(device.supportsRaytracing)});
  table.AddRow({"Raytracing From Render",
                style.Bool(device.supportsRaytracingFromRender)});
  table.AddRow({"Primitive Motion Blur",
                style.Bool(device.supportsPrimitiveMotionBlur)});
  return table;
}

Table BuildFamilySupportTable(id<MTLDevice> device, const Style& style) {
  struct FamilyEntry {
    const char* category;
    const char* name;
    MTLGPUFamily family;
  };

  std::vector<FamilyEntry> families = {
      {"Apple", "MTLGPUFamilyApple1", MTLGPUFamilyApple1},
      {"Apple", "MTLGPUFamilyApple2", MTLGPUFamilyApple2},
      {"Apple", "MTLGPUFamilyApple3", MTLGPUFamilyApple3},
      {"Apple", "MTLGPUFamilyApple4", MTLGPUFamilyApple4},
      {"Apple", "MTLGPUFamilyApple5", MTLGPUFamilyApple5},
      {"Apple", "MTLGPUFamilyApple6", MTLGPUFamilyApple6},
      {"Apple", "MTLGPUFamilyApple7", MTLGPUFamilyApple7},
      {"Apple", "MTLGPUFamilyApple8", MTLGPUFamilyApple8},
      {"Apple", "MTLGPUFamilyApple9", MTLGPUFamilyApple9},
#if defined(MAC_OS_VERSION_26_0) && \
    __MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_VERSION_26_0
      {"Apple", "MTLGPUFamilyApple10", MTLGPUFamilyApple10},
#endif
#if defined(MAC_OS_VERSION_27_0) && \
    __MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_VERSION_27_0
      {"Apple", "MTLGPUFamilyApple11", MTLGPUFamilyApple11},
#endif
      {"Common", "MTLGPUFamilyCommon1", MTLGPUFamilyCommon1},
      {"Common", "MTLGPUFamilyCommon2", MTLGPUFamilyCommon2},
      {"Common", "MTLGPUFamilyCommon3", MTLGPUFamilyCommon3},
      {"Mac", "MTLGPUFamilyMac1", MTLGPUFamilyMac1},
      {"Mac", "MTLGPUFamilyMac2", MTLGPUFamilyMac2},
      {"Mac Catalyst", "MTLGPUFamilyMacCatalyst1", MTLGPUFamilyMacCatalyst1},
      {"Mac Catalyst", "MTLGPUFamilyMacCatalyst2", MTLGPUFamilyMacCatalyst2},
      {"Metal", "MTLGPUFamilyMetal3", MTLGPUFamilyMetal3},
  };

#if defined(MAC_OS_VERSION_26_0) && \
    __MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_VERSION_26_0
  if (@available(macOS 26.0, *)) {
    families.push_back({"Metal", "MTLGPUFamilyMetal4", MTLGPUFamilyMetal4});
  }
#endif

  Table table("GPU Family Support");
  table.SetHeaders({"Category", "Family", "Supported"});

  std::string_view prev_category;
  for (const auto& entry : families) {
    const bool new_category = prev_category != entry.category;
    if (new_category && !prev_category.empty()) {
      table.AddSeparator();
    }
    table.AddRow({new_category ? entry.category : "", entry.name,
                  style.Bool([device supportsFamily:entry.family])});
    prev_category = entry.category;
  }

  return table;
}

Table BuildSampleCountsTable(id<MTLDevice> device, const Style& style) {
  Table table("Texture Sample Counts & Default Positions");
  table.SetHeaders({"Samples", "Supported", "Default Sample Positions"});
  table.SetAlignments({Alignment::kRight, Alignment::kLeft, Alignment::kLeft});

  constexpr NSUInteger kSampleCounts[] = {1, 2, 4, 8, 16, 32};
  for (NSUInteger count : kSampleCounts) {
    const bool supported = [device supportsTextureSampleCount:count];
    if (!supported) {
      table.AddRow({std::to_string(count), style.Bool(false), style.Dim("—")});
      continue;
    }

    std::vector<MTLSamplePosition> positions(count);
    [device getDefaultSamplePositions:positions.data() count:count];

    constexpr size_t kPairsPerLine = 2;
    for (size_t i = 0; i < positions.size(); i += kPairsPerLine) {
      std::string line;
      for (size_t j = i; j < std::min(positions.size(), i + kPairsPerLine);
           ++j) {
        if (j > i) {
          line.append(", ");
        }
        line.append(
            std::format("({:.4f}, {:.4f})", positions[j].x, positions[j].y));
      }
      if (i == 0) {
        table.AddRow({std::to_string(count), style.Bool(true), line});
      } else {
        table.AddRow({"", "", line});
      }
    }
  }

  return table;
}

Table BuildTextureAlignmentsTable(id<MTLDevice> device, const Style& style) {
  struct FormatEntry {
    const char* name;
    MTLPixelFormat format;
  };

  constexpr FormatEntry kFormats[] = {
      {"R8Unorm", MTLPixelFormatR8Unorm},
      {"R16Float", MTLPixelFormatR16Float},
      {"RGBA8Unorm", MTLPixelFormatRGBA8Unorm},
      {"BGRA8Unorm", MTLPixelFormatBGRA8Unorm},
      {"RGB10A2Unorm", MTLPixelFormatRGB10A2Unorm},
      {"RGBA16Float", MTLPixelFormatRGBA16Float},
      {"RGBA32Float", MTLPixelFormatRGBA32Float},
  };

  Table table("Texture Alignments & Sparse Tile Sizes");
  table.SetHeaders({"Pixel Format", "Linear Align", "Buffer Align",
                    "Sparse 2D Tile", "Sparse 3D Tile"});
  table.SetAlignments({Alignment::kLeft, Alignment::kRight, Alignment::kRight,
                       Alignment::kLeft, Alignment::kLeft});

  for (const auto& entry : kFormats) {
    const NSUInteger linear_align =
        [device minimumLinearTextureAlignmentForPixelFormat:entry.format];
    const NSUInteger buffer_align =
        [device minimumTextureBufferAlignmentForPixelFormat:entry.format];
    const MTLSize tile_2d =
        [device sparseTileSizeWithTextureType:MTLTextureType2D
                                  pixelFormat:entry.format
                                  sampleCount:1];
    const MTLSize tile_3d =
        [device sparseTileSizeWithTextureType:MTLTextureType3D
                                  pixelFormat:entry.format
                                  sampleCount:1];

    const std::string tile_2d_str =
        tile_2d.width > 0 ? MTLSizeToString(tile_2d) : style.Dim("—");
    const std::string tile_3d_str =
        tile_3d.width > 0 ? MTLSizeToString(tile_3d) : style.Dim("—");

    table.AddRow({entry.name, FormatBytesCompact(linear_align),
                  FormatBytesCompact(buffer_align), tile_2d_str, tile_3d_str});
  }

  return table;
}

Table BuildCounterSamplingPointsTable(id<MTLDevice> device,
                                      const Style& style) {
  struct SamplingPointEntry {
    const char* name;
    MTLCounterSamplingPoint point;
  };

  constexpr SamplingPointEntry kPoints[] = {
      {"At Stage Boundary", MTLCounterSamplingPointAtStageBoundary},
      {"At Draw Boundary", MTLCounterSamplingPointAtDrawBoundary},
      {"At Dispatch Boundary", MTLCounterSamplingPointAtDispatchBoundary},
      {"At Tile Dispatch Boundary",
       MTLCounterSamplingPointAtTileDispatchBoundary},
      {"At Blit Boundary", MTLCounterSamplingPointAtBlitBoundary},
  };

  Table table("Counter Sampling Points");
  table.SetHeaders({"Sampling Point", "Supported"});
  for (const auto& entry : kPoints) {
    table.AddRow(
        {entry.name, style.Bool([device supportsCounterSampling:entry.point])});
  }
  return table;
}

Table BuildCounterSetsTable(id<MTLDevice> device, const Style& style) {
  Table table("Counter Sets");
  table.SetHeaders({"Counter Set", "Counter"});

  if (device.counterSets.count == 0u) {
    table.AddRow({style.Dim("(none)"), ""});
    return table;
  }

  bool first_set = true;
  for (id<MTLCounterSet> set in device.counterSets) {
    if (!first_set) {
      table.AddSeparator();
    }
    first_set = false;

    const std::string set_name = ToStdString(set.name);
    if (set.counters.count == 0u) {
      table.AddRow({set_name, style.Dim("(none)")});
      continue;
    }

    bool first_counter = true;
    for (id<MTLCounter> counter in set.counters) {
      table.AddRow({first_counter ? set_name : "", ToStdString(counter.name)});
      first_counter = false;
    }
  }

  return table;
}

void DumpDeviceInfo(id<MTLDevice> device,
                    size_t index,
                    std::optional<uint64_t> default_registry_id,
                    const Style& style,
                    std::ostream& out) {
  const std::string banner =
      std::format("Device {}: {}", index, ToStdString(device.name));

  const Table overview = BuildOverviewTable(device, default_registry_id, style);
  const Table limits = BuildLimitsTable(device, style);
  const Table features = BuildFeaturesTable(device, style);
  const Table families = BuildFamilySupportTable(device, style);
  const Table sample_counts = BuildSampleCountsTable(device, style);
  const Table alignments = BuildTextureAlignmentsTable(device, style);
  const Table sampling_points = BuildCounterSamplingPointsTable(device, style);
  const Table counters = BuildCounterSetsTable(device, style);

  const size_t kv_col0_width = std::max(
      {overview.ComputeColumnWidths()[0], limits.ComputeColumnWidths()[0],
       features.ComputeColumnWidths()[0],
       sampling_points.ComputeColumnWidths()[0]});

  const auto kv_min_width = [&](const Table& t) {
    auto w = t.ComputeColumnWidths();
    w[0] = std::max(w[0], kv_col0_width);
    return w[0] + w[1] + 7;  // │ + sp + w0 + sp + │ + sp + w1 + sp + │
  };

  const size_t total_width = std::max({
      size_t{72},
      DisplayWidth(banner) + 4,
      kv_min_width(overview),
      kv_min_width(limits),
      kv_min_width(features),
      kv_min_width(sampling_points),
      families.NaturalWidth(),
      sample_counts.NaturalWidth(),
      alignments.NaturalWidth(),
      counters.NaturalWidth(),
  });

  RenderBanner(out, banner, style, total_width);
  out << '\n';
  overview.Render(out, style, total_width, {kv_col0_width});
  out << '\n';
  limits.Render(out, style, total_width, {kv_col0_width});
  out << '\n';
  features.Render(out, style, total_width, {kv_col0_width});
  out << '\n';
  families.Render(out, style, total_width);
  out << '\n';
  sample_counts.Render(out, style, total_width);
  out << '\n';
  alignments.Render(out, style, total_width);
  out << '\n';
  sampling_points.Render(out, style, total_width, {kv_col0_width});
  out << '\n';
  counters.Render(out, style, total_width);
}

}  // namespace

bool Main() {
  auto devices = MTLCopyAllDevices();
  if (devices.count == 0u) {
    std::cerr << "No Metal devices found." << std::endl;
    return false;
  }

  std::optional<uint64_t> default_registry_id;
  if (id<MTLDevice> default_device = MTLCreateSystemDefaultDevice()) {
    default_registry_id = default_device.registryID;
  }

  const Style style = Style::Auto();
  const std::string os_version =
      ToStdString(NSProcessInfo.processInfo.operatingSystemVersionString);
  std::cout << "Metal Info — macOS " << os_version << " (" << devices.count
            << " device" << (devices.count == 1u ? "" : "s") << " found)\n\n";

  size_t index = 0;
  for (id<MTLDevice> device in devices) {
    if (index > 0) {
      std::cout << '\n';
    }
    DumpDeviceInfo(device, index++, default_registry_id, style, std::cout);
  }

  return true;
}

}  // namespace metalinfo

int main(int argc, char const* argv[]) {
  @autoreleasepool {
    return metalinfo::Main() ? EXIT_SUCCESS : EXIT_FAILURE;
  }
}
