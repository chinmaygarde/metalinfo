#include <Foundation/Foundation.h>
#include <Metal/Metal.h>

#include <algorithm>
#include <cstdlib>
#include <format>
#include <iostream>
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

Table BuildOverviewTable(id<MTLDevice> device, const Style& style) {
  Table table("Device Overview");
  table.SetHeaders({"Property", "Value"});
  table.AddRow({"Name", ToStdString(device.name)});
  table.AddRow({"Registry ID", std::format("{:#x}", device.registryID)});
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
  table.AddRow({"Sparse Tile Size", FormatBytes(device.sparseTileSizeInBytes)});
  table.AddRow({"Max Threads Per Threadgroup",
                MTLSizeToString(device.maxThreadsPerThreadgroup)});
  table.AddRow({"Max Argument Buffer Sampler Count",
                FormatNumber(device.maxArgumentBufferSamplerCount)});
  table.AddRow({"Max Transfer Rate", FormatByteRate(device.maxTransferRate)});
  table.AddRow({"Max Concurrent Compilation Tasks",
                FormatNumber(device.maximumConcurrentCompilationTaskCount)});
  table.AddRow({"Maximize Concurrent Compilation",
                style.Bool(device.shouldMaximizeConcurrentCompilation)});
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

  constexpr FamilyEntry kFamilies[] = {
      {"Apple", "MTLGPUFamilyApple1", MTLGPUFamilyApple1},
      {"Apple", "MTLGPUFamilyApple2", MTLGPUFamilyApple2},
      {"Apple", "MTLGPUFamilyApple3", MTLGPUFamilyApple3},
      {"Apple", "MTLGPUFamilyApple4", MTLGPUFamilyApple4},
      {"Apple", "MTLGPUFamilyApple5", MTLGPUFamilyApple5},
      {"Apple", "MTLGPUFamilyApple6", MTLGPUFamilyApple6},
      {"Apple", "MTLGPUFamilyApple7", MTLGPUFamilyApple7},
      {"Apple", "MTLGPUFamilyApple8", MTLGPUFamilyApple8},
      {"Apple", "MTLGPUFamilyApple9", MTLGPUFamilyApple9},
      {"Common", "MTLGPUFamilyCommon1", MTLGPUFamilyCommon1},
      {"Common", "MTLGPUFamilyCommon2", MTLGPUFamilyCommon2},
      {"Common", "MTLGPUFamilyCommon3", MTLGPUFamilyCommon3},
      {"Mac", "MTLGPUFamilyMac1", MTLGPUFamilyMac1},
      {"Mac", "MTLGPUFamilyMac2", MTLGPUFamilyMac2},
      {"Mac Catalyst", "MTLGPUFamilyMacCatalyst1", MTLGPUFamilyMacCatalyst1},
      {"Mac Catalyst", "MTLGPUFamilyMacCatalyst2", MTLGPUFamilyMacCatalyst2},
      {"Metal", "MTLGPUFamilyMetal3", MTLGPUFamilyMetal3},
  };

  Table table("GPU Family Support");
  table.SetHeaders({"Category", "Family", "Supported"});

  std::string_view prev_category;
  for (const auto& entry : kFamilies) {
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
                    const Style& style,
                    std::ostream& out) {
  const std::string banner =
      std::format("Device {}: {}", index, ToStdString(device.name));

  const Table overview = BuildOverviewTable(device, style);
  const Table limits = BuildLimitsTable(device, style);
  const Table features = BuildFeaturesTable(device, style);
  const Table families = BuildFamilySupportTable(device, style);
  const Table counters = BuildCounterSetsTable(device, style);

  const size_t kv_col0_width = std::max({overview.ComputeColumnWidths()[0],
                                         limits.ComputeColumnWidths()[0],
                                         features.ComputeColumnWidths()[0]});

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
      families.NaturalWidth(),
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
  counters.Render(out, style, total_width);
}

}  // namespace

bool Main() {
  auto devices = MTLCopyAllDevices();
  if (devices.count == 0u) {
    std::cerr << "No Metal devices found." << std::endl;
    return false;
  }

  const Style style = Style::Auto();
  std::cout << "Found " << devices.count << " Metal device"
            << (devices.count == 1u ? "" : "s") << ".\n\n";

  size_t index = 0;
  for (id<MTLDevice> device in devices) {
    if (index > 0) {
      std::cout << '\n';
    }
    DumpDeviceInfo(device, index++, style, std::cout);
  }

  return true;
}

}  // namespace metalinfo

int main(int argc, char const* argv[]) {
  @autoreleasepool {
    return metalinfo::Main() ? EXIT_SUCCESS : EXIT_FAILURE;
  }
}
