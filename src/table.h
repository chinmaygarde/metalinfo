#pragma once

#include <cstddef>
#include <cstdint>
#include <ostream>
#include <string>
#include <string_view>
#include <vector>

namespace metalinfo {

enum class Alignment {
  kLeft,
  kRight,
};

struct Style {
  bool color = false;

  static Style Auto();

  std::string Border(std::string_view text) const;
  std::string Title(std::string_view text) const;
  std::string Header(std::string_view text) const;
  std::string Bool(bool value) const;
  std::string Dim(std::string_view text) const;
};

size_t DisplayWidth(std::string_view text);

class Table {
 public:
  explicit Table(std::string title = {});

  void SetHeaders(std::vector<std::string> headers);
  void SetAlignments(std::vector<Alignment> alignments);
  void AddRow(std::vector<std::string> cells);
  void AddSeparator();

  size_t ColumnCount() const;
  std::vector<size_t> ComputeColumnWidths() const;
  size_t NaturalWidth() const;

  void Render(std::ostream& out,
              const Style& style,
              size_t min_total_width = 0,
              const std::vector<size_t>& min_col_widths = {}) const;

 private:
  struct Row {
    bool is_separator = false;
    std::vector<std::string> cells;
  };

  std::string title_;
  std::vector<std::string> headers_;
  std::vector<Alignment> alignments_;
  std::vector<Row> rows_;
};

void RenderBanner(std::ostream& out,
                  std::string_view text,
                  const Style& style,
                  size_t min_width = 0);

std::string FormatNumber(uint64_t value);
std::string FormatBytes(uint64_t bytes);
std::string FormatBytesCompact(uint64_t bytes);
std::string FormatByteRate(uint64_t bytes_per_second);
std::string FormatFrequency(uint64_t hz);

}  // namespace metalinfo
