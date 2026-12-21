import QtQuick

// A single line of upright items. The fit plan measures length along it,
// including when the dock runs from top to bottom.
Grid {
  required property bool vertical
  readonly property real naturalLength: vertical ? implicitHeight : implicitWidth
  // Release the previous limit first. Setting both limits to 1, even
  // transiently, would discard every cell but the first during a move.
  columns: -1
  rows: 1
  onVerticalChanged: {
    if (vertical) { rows = -1; columns = 1 }
    else { columns = -1; rows = 1 }
  }
}
