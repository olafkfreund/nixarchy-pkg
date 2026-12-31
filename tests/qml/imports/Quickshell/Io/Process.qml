// A Process that runs nothing.
//
// Tests drive the collector and process signals directly. Nothing is
// spawned, buffered or parsed by this stub.
import QtQuick

QtObject {
  id: process
  property var command: []
  property bool running: false
  property var stdout: null
  property bool failNextStart: false

  signal started()
  signal exited(int code, int status)

  onRunningChanged: {
    if (!running) return
    if (failNextStart) failNextStart = false
    else process.started()
  }

  // Pretend the adapter answered. The collector is whatever the subject
  // attached, so this drives the real handler the subject wrote.
  function deliver(text) {
    feedAnswer(text)
    running = false
  }

  function feedAnswer(text) {
    if (stdout && stdout.feed) stdout.feed(text)
  }

  // Quickshell finishes the stream and emits exited before runningChanged.
  // shortcut: running changes with its signal in QML, check the actual value in Quickshell.
  function complete(text, code = 0) {
    if (text !== null) feedAnswer(text)
    exited(code, 0)
    running = false
  }

  function failToStart() {
    running = false
  }

  // Pretend the process ended without answering.
  function finish(code) {
    running = false
    exited(code, 0)
  }
}
