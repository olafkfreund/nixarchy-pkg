// A FileView that touches no file. `disk` is what a real one would hold.
import QtQuick

QtObject {
  property string path: ""
  property bool blockLoading: false
  property bool blockWrites: false
  property bool atomicWrites: false
  property bool printErrors: true
  property string disk: ""
  property bool failWrites: false

  signal saved()
  signal saveFailed(int error)

  function text() { return disk }
  function setText(t) {
    if (failWrites) { saveFailed(1); return }
    disk = t
    saved()
  }
}
