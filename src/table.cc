#include "table.h"

#include <unistd.h>

#include <algorithm>
#include <cstdlib>
#include <format>

namespace metalinfo {

namespace {

constexpr std::string_view kReset = "\033[0m";
constexpr std::string_view kBold = "\033[1m";
constexpr std::string_view kDim = "\033[2m";
constexpr std::string_view kBoldCyan = "\033[1;36m";
constexpr std::string_view kGreen = "\033[32m";
constexpr std::string_view kRed = "\033[31m";

std::string Repeat(std::string_view str, size_t count) {
  std::string result;
  result.reserve(str.size() * count);
  for (size_t i = 0; i < count; ++i) {
    result.append(str);
  }
  return result;
}

std::string PadCell(std::string_view text, size_t width, Alignment alignment) {
  const size_t visible = DisplayWidth(text);
  const size_t pad = visible < width ? width - visible : 0;
  if (alignment == Alignment::kRight) {
    return std::string(pad, ' ') + std::string(text);
  }
  return std::string(text) + std::string(pad, ' ');
}

void WriteHorizontalBorder(std::ostream& out,
                           const Style& style,
                           const std::vector<size_t>& widths,
                           std::string_view left,
                           std::string_view mid,
                           std::string_view right) {
  std::string line;
  line.append(left);
  for (size_t i = 0; i < widths.size(); ++i) {
    if (i > 0) {
      line.append(mid);
    }
    line.append(Repeat("─", widths[i] + 2));
  }
  line.append(right);
  out << style.Border(line) << '\n';
}

size_t InnerWidthForColumns(const std::vector<size_t>& widths) {
  if (widths.empty()) {
    return 0;
  }
  size_t inner = widths.size() - 1;
  for (size_t w : widths) {
    inner += w + 2;
  }
  return inner;
}

}  // namespace

Style Style::Auto() {
  const bool is_tty = isatty(STDOUT_FILENO) == 1;
  const bool no_color = std::getenv("NO_COLOR") != nullptr;
  return Style{.color = is_tty && !no_color};
}

std::string Style::Border(std::string_view text) const {
  if (!color) {
    return std::string(text);
  }
  return std::format("{}{}{}", kDim, text, kReset);
}

std::string Style::Title(std::string_view text) const {
  if (!color) {
    return std::string(text);
  }
  return std::format("{}{}{}", kBoldCyan, text, kReset);
}

std::string Style::Header(std::string_view text) const {
  if (!color) {
    return std::string(text);
  }
  return std::format("{}{}{}", kBold, text, kReset);
}

std::string Style::Bool(bool value) const {
  if (value) {
    if (!color) {
      return "Yes";
    }
    return std::format("{}✓ Yes{}", kGreen, kReset);
  }
  if (!color) {
    return "No";
  }
  return std::format("{}✗ No{}", kRed, kReset);
}

std::string Style::Dim(std::string_view text) const {
  if (!color) {
    return std::string(text);
  }
  return std::format("{}{}{}", kDim, text, kReset);
}

size_t DisplayWidth(std::string_view text) {
  size_t width = 0;
  for (size_t i = 0; i < text.size();) {
    const unsigned char c = static_cast<unsigned char>(text[i]);
    if (c == '\033' && i + 1 < text.size() && text[i + 1] == '[') {
      i += 2;
      while (i < text.size() && text[i] != 'm') {
        ++i;
      }
      if (i < text.size()) {
        ++i;
      }
      continue;
    }
    if ((c & 0xC0) != 0x80) {
      ++width;
    }
    ++i;
  }
  return width;
}

Table::Table(std::string title) : title_(std::move(title)) {}

void Table::SetHeaders(std::vector<std::string> headers) {
  headers_ = std::move(headers);
}

void Table::SetAlignments(std::vector<Alignment> alignments) {
  alignments_ = std::move(alignments);
}

void Table::AddRow(std::vector<std::string> cells) {
  rows_.push_back(Row{.is_separator = false, .cells = std::move(cells)});
}

void Table::AddSeparator() {
  if (!rows_.empty() && !rows_.back().is_separator) {
    rows_.push_back(Row{.is_separator = true, .cells = {}});
  }
}

size_t Table::ColumnCount() const {
  size_t count = headers_.size();
  for (const auto& row : rows_) {
    if (!row.is_separator) {
      count = std::max(count, row.cells.size());
    }
  }
  return count;
}

std::vector<size_t> Table::ComputeColumnWidths() const {
  const size_t cols = ColumnCount();
  std::vector<size_t> widths(cols, 0);
  for (size_t i = 0; i < headers_.size(); ++i) {
    widths[i] = std::max(widths[i], DisplayWidth(headers_[i]));
  }
  for (const auto& row : rows_) {
    if (row.is_separator) {
      continue;
    }
    for (size_t i = 0; i < row.cells.size(); ++i) {
      widths[i] = std::max(widths[i], DisplayWidth(row.cells[i]));
    }
  }
  return widths;
}

size_t Table::NaturalWidth() const {
  const auto widths = ComputeColumnWidths();
  size_t inner = InnerWidthForColumns(widths);
  if (!title_.empty()) {
    inner = std::max(inner, DisplayWidth(title_) + 2);
  }
  return inner + 2;
}

void Table::Render(std::ostream& out,
                   const Style& style,
                   size_t min_total_width,
                   const std::vector<size_t>& min_col_widths) const {
  auto widths = ComputeColumnWidths();
  if (widths.empty()) {
    return;
  }

  for (size_t i = 0; i < std::min(widths.size(), min_col_widths.size()); ++i) {
    widths[i] = std::max(widths[i], min_col_widths[i]);
  }

  size_t inner = InnerWidthForColumns(widths);
  size_t required_inner = inner;
  if (!title_.empty()) {
    required_inner = std::max(required_inner, DisplayWidth(title_) + 2);
  }
  if (min_total_width > 2) {
    required_inner = std::max(required_inner, min_total_width - 2);
  }
  if (required_inner > inner) {
    widths.back() += required_inner - inner;
    inner = required_inner;
  }

  const std::string vbar = style.Border("│");

  if (!title_.empty()) {
    out << style.Border("┌" + Repeat("─", inner) + "┐") << '\n';
    const std::string padded_title =
        PadCell(style.Title(title_), inner - 2, Alignment::kLeft);
    out << vbar << ' ' << padded_title << ' ' << vbar << '\n';
    WriteHorizontalBorder(out, style, widths, "├", "┬", "┤");
  } else {
    WriteHorizontalBorder(out, style, widths, "┌", "┬", "┐");
  }

  if (!headers_.empty()) {
    out << vbar;
    for (size_t i = 0; i < widths.size(); ++i) {
      const std::string_view text =
          i < headers_.size() ? std::string_view(headers_[i]) : "";
      const Alignment align =
          i < alignments_.size() ? alignments_[i] : Alignment::kLeft;
      out << ' ' << PadCell(style.Header(text), widths[i], align) << ' '
          << vbar;
    }
    out << '\n';
    WriteHorizontalBorder(out, style, widths, "├", "┼", "┤");
  }

  for (size_t r = 0; r < rows_.size(); ++r) {
    const auto& row = rows_[r];
    if (row.is_separator) {
      if (r + 1 < rows_.size()) {
        WriteHorizontalBorder(out, style, widths, "├", "┼", "┤");
      }
      continue;
    }
    out << vbar;
    for (size_t i = 0; i < widths.size(); ++i) {
      const std::string_view text =
          i < row.cells.size() ? std::string_view(row.cells[i]) : "";
      const Alignment align =
          i < alignments_.size() ? alignments_[i] : Alignment::kLeft;
      out << ' ' << PadCell(text, widths[i], align) << ' ' << vbar;
    }
    out << '\n';
  }

  WriteHorizontalBorder(out, style, widths, "└", "┴", "┘");
}

void RenderBanner(std::ostream& out,
                  std::string_view text,
                  const Style& style,
                  size_t min_width) {
  const size_t text_width = DisplayWidth(text);
  size_t inner = text_width + 2;
  if (min_width > 2) {
    inner = std::max(inner, min_width - 2);
  }

  out << style.Border("╔" + Repeat("═", inner) + "╗") << '\n';
  out << style.Border("║") << ' '
      << PadCell(style.Title(text), inner - 2, Alignment::kLeft) << ' '
      << style.Border("║") << '\n';
  out << style.Border("╚" + Repeat("═", inner) + "╝") << '\n';
}

std::string FormatNumber(uint64_t value) {
  std::string raw = std::to_string(value);
  std::string result;
  result.reserve(raw.size() + raw.size() / 3);
  const size_t len = raw.size();
  for (size_t i = 0; i < len; ++i) {
    if (i > 0 && (len - i) % 3 == 0) {
      result.push_back(',');
    }
    result.push_back(raw[i]);
  }
  return result;
}

std::string FormatBytes(uint64_t bytes) {
  constexpr uint64_t kKiB = 1024ULL;
  constexpr uint64_t kMiB = kKiB * 1024ULL;
  constexpr uint64_t kGiB = kMiB * 1024ULL;
  constexpr uint64_t kTiB = kGiB * 1024ULL;

  if (bytes < kKiB) {
    return std::format("{} B", bytes);
  }

  uint64_t unit = kKiB;
  std::string_view suffix = "KiB";
  if (bytes >= kTiB) {
    unit = kTiB;
    suffix = "TiB";
  } else if (bytes >= kGiB) {
    unit = kGiB;
    suffix = "GiB";
  } else if (bytes >= kMiB) {
    unit = kMiB;
    suffix = "MiB";
  }

  if (bytes % unit == 0) {
    return std::format("{} {} ({} B)", bytes / unit, suffix,
                       FormatNumber(bytes));
  }
  const double scaled = static_cast<double>(bytes) / static_cast<double>(unit);
  return std::format("{:.2f} {} ({} B)", scaled, suffix, FormatNumber(bytes));
}

std::string FormatBytesCompact(uint64_t bytes) {
  constexpr uint64_t kKiB = 1024ULL;
  constexpr uint64_t kMiB = kKiB * 1024ULL;
  constexpr uint64_t kGiB = kMiB * 1024ULL;
  constexpr uint64_t kTiB = kGiB * 1024ULL;

  if (bytes < kKiB) {
    return std::format("{} B", bytes);
  }

  uint64_t unit = kKiB;
  std::string_view suffix = "KiB";
  if (bytes >= kTiB) {
    unit = kTiB;
    suffix = "TiB";
  } else if (bytes >= kGiB) {
    unit = kGiB;
    suffix = "GiB";
  } else if (bytes >= kMiB) {
    unit = kMiB;
    suffix = "MiB";
  }

  if (bytes % unit == 0) {
    return std::format("{} {}", bytes / unit, suffix);
  }
  const double scaled = static_cast<double>(bytes) / static_cast<double>(unit);
  return std::format("{:.2f} {}", scaled, suffix);
}

std::string FormatByteRate(uint64_t bytes_per_second) {
  if (bytes_per_second == 0) {
    return "0 B/s";
  }
  constexpr uint64_t kKiB = 1024ULL;
  constexpr uint64_t kMiB = kKiB * 1024ULL;
  constexpr uint64_t kGiB = kMiB * 1024ULL;
  constexpr uint64_t kTiB = kGiB * 1024ULL;

  if (bytes_per_second < kKiB) {
    return std::format("{} B/s", bytes_per_second);
  }

  uint64_t unit = kKiB;
  std::string_view suffix = "KiB/s";
  if (bytes_per_second >= kTiB) {
    unit = kTiB;
    suffix = "TiB/s";
  } else if (bytes_per_second >= kGiB) {
    unit = kGiB;
    suffix = "GiB/s";
  } else if (bytes_per_second >= kMiB) {
    unit = kMiB;
    suffix = "MiB/s";
  }

  if (bytes_per_second % unit == 0) {
    return std::format("{} {} ({} B/s)", bytes_per_second / unit, suffix,
                       FormatNumber(bytes_per_second));
  }
  const double scaled =
      static_cast<double>(bytes_per_second) / static_cast<double>(unit);
  return std::format("{:.2f} {} ({} B/s)", scaled, suffix,
                     FormatNumber(bytes_per_second));
}

std::string FormatFrequency(uint64_t hz) {
  constexpr uint64_t kKHz = 1000ULL;
  constexpr uint64_t kMHz = 1000ULL * 1000ULL;
  constexpr uint64_t kGHz = 1000ULL * 1000ULL * 1000ULL;

  if (hz < kKHz) {
    return std::format("{} Hz", hz);
  }

  uint64_t unit = kKHz;
  std::string_view suffix = "kHz";
  if (hz >= kGHz) {
    unit = kGHz;
    suffix = "GHz";
  } else if (hz >= kMHz) {
    unit = kMHz;
    suffix = "MHz";
  }

  if (hz % unit == 0) {
    return std::format("{} {} ({} Hz)", hz / unit, suffix, FormatNumber(hz));
  }
  const double scaled = static_cast<double>(hz) / static_cast<double>(unit);
  return std::format("{:.2f} {} ({} Hz)", scaled, suffix, FormatNumber(hz));
}

}  // namespace metalinfo
