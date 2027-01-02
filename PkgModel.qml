pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "Rows.js" as Rows

// Everything the card draws, and the only thing that talks to the machine.
//
// The plugin runs inside the shared Omarchy shell, so a QML error here is a
// degraded desktop rather than a broken panel. That is why all the work
// happens in bin/nixarchy-pkg and this file only reads JSON: a failure over
// there arrives as {"ok":false,"error":...} and is drawn as a message,
// where a failure in here has nowhere to go.
//
// Nothing is predicted. Every write re-reads the state the adapter reports
// rather than assuming the toggle went the way it was asked, because the
// nixarchy writers refuse things -- an unfree package under a policy that
// forbids it, an id that drifted out of the catalogue -- and a panel that
// assumed success would draw a lie.
//
// A singleton (qmldir), so the engine owns it and a write, a reindex, a check
// or an apply keeps running when the menu is unloaded. Menu sets `host` on
// open; a result that lands while the menu is gone stays here for the next one.
Singleton {
  id: root

  // The surface showing this model; it provides startNaming(). Set by Menu on
  // open, null (or a dead reference) while no menu is loaded.
  property var host: null

  // The adapter sits next to this file, so the plugin works from wherever
  // it was installed without putting anything on $PATH.
  readonly property string script:
    Qt.resolvedUrl("bin/nixarchy-pkg").toString().replace(/^file:\/\//, "")

  readonly property var tabs: ["Find", "Apps", "Services", "Selection", "Options", "Drafts", "Flakes", "Queue"]
  property int tab: 0

  // The everyday tabs, or all of them. A hidden tab keeps its number: the
  // strip does not draw it and a step goes past it.
  property bool allTabs: false
  function tabShown(i) { return allTabs || !["Options", "Drafts", "Flakes"].includes(tabs[i]) }

  function setAllTabs(on) {
    allTabs = on
    if (!tabShown(tab)) showTab("Find")
    _tabsFile.setText(on ? "all\n" : "few\n")
  }

  // The panel's own memory, not the adapter's: a state answer that began
  // before a press must not undo it.
  property FileView _tabsFile: FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/nixarchy/pkg-tabs"
    blockLoading: true
    blockWrites: true
    atomicWrites: true
    printErrors: false
    onSaveFailed: root.reportError("could not remember the tabs; this choice holds until the next login")
  }
  function _readTabs() { allTabs = _tabsFile.text().trim() === "all" }
  Component.onCompleted: _readTabs()

  // The number a tab label carries, or "" for none. Same rule as the bar badge.
  function tabCount(i) {
    if (tabs[i] === "Selection") return state && state.packages ? String(state.packages.length) : ""
    if (tabs[i] === "Queue") return homeIssue ? (homeIssue.status === "blocked" ? "!" : "?")
                      : queued > 0 ? String(queued)
                      : (queued === -1 && queueError ? "?" : "")
    return ""
  }
  readonly property string tabName: tabs[tab]

  // What the catalogue tabs draw, straight from `state`.
  property var state: ({})
  property var userScope: ({ available: false, reason: "user scope is not available yet" })
  // What the search tabs draw, from `search`. Kept apart from `state` so
  // that typing a query never disturbs what is known about the selection.
  property var results: []
  property string query: ""
  property bool searchLoading: false
  property string searchError: ""
  // The same, in the words that fit while there is no index (#148).
  readonly property string searchProblem: searchError === "" || !index || index.status !== "missing" ? searchError
    : reindexing ? "building the search index -- results appear when it is done"
    : searchError + (indexNote ? " \u2014 " + indexNote : "")

  // The Flakes tab. `inspected` is what `flake show` last answered about
  // a flakeref, kept apart from `state` the way `results` is kept apart
  // from it for search: one is what the machine has, the other is what
  // was asked about something it does not have yet.
  property var inspected: null
  property bool inspecting: false
  property string _inspectAs: ""
  property var pendingDeclare: null

  property int cursor: 0
  // -1 is "not known": no answer yet, or the last one was an error. 0 is
  // the truth that nothing is queued, and the two must not be confused.
  property int queued: -1
  property var pendingData: null
  property string queueError: ""
  readonly property var homeIssue: !queueError && pendingData ? (pendingData.homeIssue || null) : null
  readonly property string homeIssueReason: homeIssue
    ? String(homeIssue.reason || "could not establish what Home Manager will apply") : ""
  property var checkResult: null
  property bool checkRunning: false
  property string detailText: ""
  // "" | "reading" | "armed". The pins an apply sends are frozen from a
  // fresh read at arming time, so what is built is what was shown.
  property string armingState: ""
  property string armedKind: ""
  property var armedPins: ({})
  property string armedFingerprint: ""
  property int _pendingWant: 0
  property int _pendingRun: 0
  property int _armWant: 0
  property bool _pendingAgain: false
  property bool _readerAgain: false
  property bool _readerAbsorbed: true
  property bool _optionsAgain: false
  property bool _optionsAbsorbed: true
  property bool _searchAgain: false
  property bool _searchAbsorbed: true
  property int _searchGeneration: 0
  property int _searchRunGeneration: 0
  property int _searchRequest: 0
  // False from a pending run's start until its answer is absorbed, so a
  // rerun never starts before the answer it follows (exit and stdout come
  // in either order).
  property bool _pendingAbsorbed: true
  // A check's answer counts only while its run is the current one; check()
  // and cancelCheck() both move _checkToken on.
  property int _checkToken: 0
  property int _checkRun: 0
  property string _afterCheck: ""
  property var _deferredArgs: []
  property bool neverApplied: false
  property bool indexStale: false
  // Where the option list came from: "flake" (the host's own flake, read by
  // `options refresh`), "system" (the NixOS manual: today's index), or ""
  // before any answer. Kept like indexStale.
  property string optionsSource: ""
  property bool optionsStale: false
  property string optionsError: ""
  readonly property bool optionsReading: _optionsRefresh.running || (reindexing && !_reindexQuiet)
  readonly property string optionsStatus: {
    if (optionsReading) return "options: reading your flake\u2026"
    if (optionsError !== "") return "options: " + optionsError
    if (optionsSource === "system") return "options: system manual"
    if (optionsSource === "flake" && optionsStale) return "options: your flake (stale)"
    return ""
  }
  // One automatic refresh per panel session for a cache found stale, or never
  // read, on opening; and one after each apply.
  property bool _optionsAuto: false
  property bool _optionsWanted: false
  // One automatic rebuild per reason: again only after a fresh index or an apply.
  property bool _indexAuto: false
  // The running rebuild is the panel's own, so it leaves the message line alone.
  property bool _reindexQuiet: false
  // Why the last automatic rebuild did not help.
  property string indexNote: ""
  property var index: null
  property bool busy: false
  property bool reindexing: false
  property bool _reindexAnswered: false
  property string message: ""
  property bool messageUrgent: false
  onMessageChanged: {
    messageUrgent = false
    // A second press counts only while its reason is still on screen.
    if (armedAdd !== "" && message !== _armedAddText) { armedAdd = ""; _channelArmTimer.stop() }
  }

  // A status read may replace or clear only an error that a read reported.
  property bool _errorFromRead: false

  function reportError(text, fromRead = false) {
    message = text
    messageUrgent = true
    _errorFromRead = fromRead
  }

  // The package a SHIFT+RETURN has been pressed once for. Arming is
  // deliberately a property of a NAME, not of the cursor: the danger is
  // arming on one row and committing on another, so the confirm compares
  // the name back rather than trusting the cursor to have stayed put.
  // disarm() is called from everything that moves the list, and the
  // comparison is the belt to its braces.
  property string armedChannel: ""
  // "<scope>:<name>" of a package that is broken, insecure or already an app,
  // after its first press; the scope is "other" for SHIFT+RETURN on an app. At most one of the two is ever armed.
  property string armedAdd: ""
  property string _armedAddText: ""
  property Timer _channelArmTimer: Timer {
    interval: 10000   // there is a sentence to read
    onTriggered: root.disarmChannel()
  }
  onCursorChanged: disarmChannel()

  // The log of a running apply, as lines. Plain text throughout: this is a
  // build log and whatever it contains is external.
  property var applyLog: []
  property bool applying: false
  property string applyOutcome: ""
  readonly property string buildStatus: applying ? "Build running"
    : applyOutcome === "ok" ? "Last in-panel build applied"
    : applyOutcome === "failed" ? "Last in-panel build failed"
    : applyOutcome === "unknown" ? "Last in-panel build ended without a result" : ""
  // Whether the card is showing the log, which is not the same question as
  // whether a build is running. Detaching stops watching; it does not stop
  // the build, and the two were conflated -- ESC cleared the lines and left
  // an empty pane that still swallowed every key.
  property bool logDetached: false
  readonly property bool showingLog: !logDetached && (applying || applyLog.length > 0)

  // Not "stateChanged": `state` is a property, so Qt generates that signal
  // itself and declaring it again shadows the one bindings listen to.
  signal refreshed()
  // Naming cancelled because the user LEFT, not because they pressed ESC.
  // Menu.qml restores the flakeref to the field on ESC, on purpose, so the
  // two cancellations cannot share one notification (#43).
  signal namingAbandoned()
  // The terminal apply really started (it may wait for a running check).
  signal terminalStarted()

  // ---- what the current tab shows -------------------------------------

  // Searching replaces the list on the tabs where a search makes sense.
  // Apps and Services are a finite catalogue, so there the query filters
  // what is already known rather than asking the index -- instant, and it
  // keeps the enabled state that a search row would not carry.
  readonly property bool searching: query.trim().length > 0
  readonly property bool indexTab: tabName === "Find" || tabName === "Selection" || tabName === "Options"
  // Tabs whose search answers go stale when an option is written.
  readonly property bool asksOptions: tabName === "Find" || tabName === "Options"
  // Tabs you type into: the field has the keyboard on arrival.
  readonly property bool typedTab: tabName === "Find" || tabName === "Flakes"
  readonly property bool flakeTab: tabName === "Flakes"
  readonly property bool queueTab: tabName === "Queue"

  // A Find row carries the tab it comes from, and everything about it is
  // decided as on that tab. Any other row belongs to the tab showing it.
  function viewOf(row) { return row && row.view || tabName }

  function findRows() { return Rows.findRows(root) }

  // Rows that change under the same query on Find: the selected row stays
  // selected wherever it lands. If it is gone nothing is, so the next RETURN
  // cannot act on whatever took its place.
  function changeRows(change) {
    // Results are dropped with their query, so any still here answer this one.
    if (!searching || (tabName !== "Find" && !(indexTab && results.length > 0))) { change(); return }
    const key = r => [viewOf(r), r.scope || "", r.id || r.name].join("\t")
    const row = rowAt(cursor), had = row ? key(row) : "", none = cursor < 0
    change()
    cursor = had !== "" ? rows().findIndex(r => key(r) === had) : none ? -1 : 0
    if (tabName !== "Find" && cursor < 0) cursor = 0
  }

  function rows() {
    if (tabName === "Find") return findRows()
    if (indexTab && searching) return results
    switch (tabName) {
      case "Apps": return catalogueRows(state.apps || [], "apps.nix")
      case "Services": return catalogueRows(state.services || [], "services.nix")
      case "Selection": return state.packages || []
      case "Options": return state.options || []
      case "Drafts": return state.drafts || []
      case "Flakes": return flakeRows()
      case "Queue": return queueRows()
    }
    return []
  }

  function flakeRows() { return Rows.flakeRows(root) }

  function queueRows() { return Rows.queueRows(root) }

  function filtered(list) { return Rows.filtered(root, list) }

  function catalogueRows(list, file) { return Rows.catalogueRows(root, list, file) }

  function rowAt(i) {
    var list = rows()
    return (i >= 0 && i < list.length) ? list[i] : null
  }

  readonly property int count: rows().length
  // Whatever shrank the rows -- a cancelled check, naming, a filter -- the
  // cursor must still name a row (#75).
  onCountChanged: if (cursor > Math.max(0, count - 1)) cursor = Math.max(0, count - 1)

  // "remove:<name>" or "update:<name>" while a flake row waits for its
  // second press.
  property string armedFlake: ""

  function disarmChannel() {
    if (armedChannel === "" && armedAdd === "") return
    armedChannel = ""
    armedAdd = ""
    _channelArmTimer.stop()
    message = ""
  }

  function disarm() {
    disarmChannel()
    if (armedFlake !== "") { armedFlake = ""; message = "" }
    if (armingState !== "" || armedKind !== "" || armedApply !== "") {
      armingState = ""; armedKind = ""; armedPins = ({}); armedFingerprint = ""
      armedApply = ""; _applyArmTimer.stop(); message = ""
    }
  }

  // `a` rebuilds the whole system, so it takes two presses, the way
  // SHIFT+RETURN does above (#27). The first press reads the queue afresh
  // and freezes what it will send; the second does it. "here" is the
  // panel's own apply, "terminal" the SHIFT+A route. armedApply mirrors
  // armedKind only while armed, which is what Menu.qml's cancel reads.
  property string armedApply: ""
  property Timer _applyArmTimer: Timer {
    // The adapter allows ten seconds for the Home Manager probe alone.
    interval: root.armingState === "reading" ? 15000 : 5000
    onTriggered: {
      const reading = root.armingState === "reading"
      root.disarm()
      if (reading) root.reportError("reading the queue timed out; press r on the Queue tab to retry")
    }
  }

  // True when this press is the confirming one. armedPins stay set for
  // apply() / applyInTerminal() to read, and they disarm().
  function armApply(kind) {
    if (applying) { message = "an apply is running \u2014 wait for it to finish"; return false }
    if (armingState === "armed" && kind === armedKind) {
      _applyArmTimer.stop()
      armingState = ""; armedApply = ""; message = ""
      return true
    }
    if (armingState === "reading") { message = "still reading the queue"; return false }
    disarm()
    armingState = "reading"
    armedKind = kind
    message = "reading the queue\u2026"
    refreshPending()
    _armWant = _pendingWant
    // So a read that never answers cannot leave "reading" up for good.
    _applyArmTimer.restart()
    return false
  }

  function moveCursor(delta) {
    disarm()
    var n = count
    if (n === 0) { cursor = 0; return }
    cursor = Math.max(0, Math.min(n - 1, cursor + delta))
  }

  function showTab(name) {
    const i = tabs.indexOf(name)
    if (i >= 0 && !tabShown(i)) allTabs = true
    setTab(i)
  }

  // One tab to the left (-1) or right (1). At an end it stays.
  function stepTab(d) {
    let i = tab + d
    while (i >= 0 && i < tabs.length && !tabShown(i)) i += d
    setTab(i)
  }

  function setTab(i) {
    var next = Math.max(0, Math.min(tabs.length - 1, i))
    disarm()
    invalidateInspection()
    // A mode must not outlive the tab it belongs to. Left behind, naming
    // swallowed every keystroke into the input name -- setQuery returns
    // early while it is on -- and turned RETURN into a declare against a
    // ref from the tab the user had already left (#43).
    if (naming) { cancelNaming(); namingAbandoned() }
    namingNonFlake = false
    if (next !== tab) {
      query = ""
      invalidateSearch()
    }
    pendingDeclare = null
    // No tab that way: a lost selection stays lost, so RETURN has no target (#128).
    if (next === tab && searching) return
    tab = next
    cursor = 0
  }

  // ---- talking to the adapter -----------------------------------------

  readonly property string _startError: "the adapter could not be started"

  component AdapterProcess: Process {
    id: adapter
    property int run: 0
    property bool startSeen: false
    signal startFailed()

    function launch(args) {
      run++
      startSeen = false
      command = args
      running = true
    }

    onStarted: startSeen = true
    onRunningChanged: {
      if (running || startSeen) return
      // A waiting read can already be running when the previous one emits exited.
      const stoppedRun = run
      Qt.callLater(function () {
        if (adapter.run === stoppedRun) adapter.startFailed()
      })
    }
  }

  // One process for reads, one for writes. Separate, so a slow search
  // cannot swallow the result of a toggle you pressed while it ran.
  property AdapterProcess _reader: AdapterProcess {
    stdout: StdioCollector {
      onStreamFinished: {
        root._absorb(text, false, true)
        root._readerAbsorbed = true
        root._readerRerun()
      }
    }
    onRunningChanged: root._readerRerun()
    onStartFailed: {
      root._readerAbsorbed = true
      if (root.message === "") root.reportError(root._startError, true)
      root._readerRerun()
    }
  }

  // Search reads on its own channel. Sharing _reader with refresh() meant
  // assigning .command while it was already running -- a no-op in
  // Quickshell -- so a reindex or an apply completing during a search
  // silently dropped its state read, and the footer went on claiming a
  // stale index after a successful rebuild (#43). Every other operation in
  // this file has its own Process for exactly this reason.
  property Process _searcher: Process {
    stdout: StdioCollector {
      onStreamFinished: root._settleSearch(text)
    }
    onRunningChanged: {
      if (running) return
      if (root._searchAbsorbed) {
        root._searchRerun()
        return
      }
      // Quickshell emits runningChanged, but no exited, if exec fails.
      const request = root._searchRequest
      Qt.callLater(function () {
        if (request === root._searchRequest) root._settleSearch("")
      })
    }
  }

  component WriteProcess: Process {
    id: job
    property var answer: null
    property var exitCode: null
    property bool ended: false
    property bool settled: true
    property int request: 0
    signal outcome(var answer, var exitCode)

    function startWrite(args) {
      request++
      answer = null
      exitCode = null
      ended = false
      settled = false
      command = args
      running = true
    }

    function settle() {
      settled = true
      outcome(answer, exitCode)
    }

    stdout: StdioCollector {
      onStreamFinished: {
        if (text.trim() === "") return
        if (job.settled) {
          if (job.answer === null) root.refresh()
          return
        }
        job.answer = text
        if (job.ended) job.settle()
      }
    }
    onExited: code => { job.exitCode = code }
    onRunningChanged: {
      if (running || settled) return
      ended = true
      if (answer !== null) {
        settle()
      } else {
        // A failed start only sends runningChanged. Give a late answer one turn.
        const endedRequest = request
        Qt.callLater(function () {
          if (job.request === endedRequest && !job.settled) job.settle()
        })
      }
    }
  }

  function _missingWriteAnswer(exitCode) {
    const reason = exitCode === null ? _startError
                                     : "the adapter ended without answering (exit " + exitCode + ")"
    return reason + "; nothing is known to be written"
  }

  property WriteProcess _writer: WriteProcess {
    onOutcome: function (answer, exitCode) {
      root.busy = false
      if (answer === null) {
        root.refresh()
        root.reportError(root._missingWriteAnswer(exitCode))
      } else root._absorb(answer, true)
    }
  }

  // A NixOS option write, started by OptionForm. It lives here, not in the
  // form, so unloading the menu cannot kill it or strand `busy`.
  signal optionWritten(string path, string scope, bool ok, string error)
  property string _optPath: ""
  property string _optScope: ""

  function writeOption(command, path, scope) {
    if (busy || applying) return false
    busy = true
    _optPath = path
    _optScope = scope
    _optWriter.startWrite(command)
    return true
  }

  property WriteProcess _optWriter: WriteProcess {
    onOutcome: function (answer, exitCode) {
      // A busyChanged handler can start another option write.
      const path = root._optPath
      const scope = root._optScope
      root.busy = false
      if (answer === null) {
        root.refresh()
        root.optionWritten(path, scope, false, root._missingWriteAnswer(exitCode))
        return
      }
      var data
      try { data = JSON.parse(answer) } catch (e) { data = null }
      if (data === null) {
        // No answer is not a yes (#28).
        root.refresh()
        root.optionWritten(path, scope, false,
                           "the adapter gave no answer; nothing is known to be written")
      } else if (data.ok === false) {
        // The adapter parse-checks the file and restores its backup, so a
        // refusal means nothing was written.
        root.optionWritten(path, scope, false,
                           String(data.error || data.message || "that value was refused"))
      } else {
        // The file is written whether or not anyone is watching: the panel
        // must not keep showing pre-write state (#43).
        if (data.message) root.message = String(data.message)
        root.refresh()
        root.optionWritten(path, scope, true, "")
      }
    }
  }

  // Reindex only writes the cache; its own process leaves the writer free.
  property AdapterProcess _reindexer: AdapterProcess {
    stdout: StdioCollector {
      onStreamFinished: {
        if (text.length > 0) root._reindexAnswered = true
        if (root._reindexQuiet) root._absorbQuietIndex(text)
        else root._absorb(text, false)
        // Rows on screen carry the warnings of the index they came from.
        if (!root._reindexQuiet || root.indexNote === "") root.runSearch()
      }
    }
    onExited: function (code, status) {
      root._endIndex(!root._reindexAnswered && (code !== 0 || root._reindexQuiet)
                     ? "the index rebuild ended without answering (exit " + code + ")" : "")
    }
    onStartFailed: root._endIndex(root._startError)
  }

  // Only a state read says whether the index is fresh now: the system may have
  // changed since the rebuild looked.
  function _endIndex(error) {
    reindexing = false
    if (error && _reindexQuiet) indexNote = error
    else if (error) reportError(error)
    _readState()
  }

  function _absorbQuietIndex(text) {
    if (text === "") return
    var data = null
    try { data = JSON.parse(text) } catch (e) {}
    indexNote = !data ? "could not read the adapter" : data.ok === true ? "" : String(data.error || "the rebuild failed")
  }

  // The `options` object of search and reindex, or `optionsInfo` of state.
  // A refresh failure arrives as {ok:false, error} (reindex carries one).
  function _absorbOptions(o, refreshAnswer) {
    if (o === undefined || o === null || typeof o !== "object") return
    if (o.ok === false) {
      root.optionsError = String(o.error || "could not read the options")
      return
    }
    if (o.source === undefined) return
    root.optionsSource = String(o.source)
    root.optionsStale = o.stale === true
    if (refreshAnswer && o.ok === true) root.optionsError = ""
  }

  // What the panel does by itself, one thing at a time: first the index, then
  // the options. Runs after each state read and each options read.
  function _background() {
    if (applying || reindexing || _optionsRefresh.running || !_optionsAbsorbed) return
    if (indexStale && !_indexAuto) {
      _indexAuto = true
      _launchIndex(true)
    } else if (_optionsWanted || (!_optionsAuto && (optionsSource === "flake" && optionsStale
               || optionsSource === "system" && state.flakeFound === true))) {
      _optionsAuto = true
      refreshOptions()
    }
  }

  function refreshOptions() {
    if (_optionsRefresh.running || !_optionsAbsorbed) { _optionsAgain = true; return }
    _optionsAbsorbed = false
    _optionsWanted = false
    _optionsRefresh.launch([script, "options", "refresh"])
  }

  function _optionsRerun() {
    if (_optionsRefresh.running || !_optionsAbsorbed) return
    if (_optionsAgain) { _optionsAgain = false; refreshOptions() }
    else _background()
  }

  function _finishOptionsRefresh(data) {
    _absorbOptions(data, true)
    if (data.ok === true && asksOptions && searching) runSearch()
    _optionsAbsorbed = true
    _optionsRerun()
  }

  property AdapterProcess _optionsRefresh: AdapterProcess {
    stdout: StdioCollector {
      onStreamFinished: {
        var data = null
        try { data = JSON.parse(text) } catch (e) { data = null }
        if (data === null || typeof data !== "object")
          data = { ok: false, error: "could not read the adapter" }
        root._finishOptionsRefresh(data)
      }
    }
    onRunningChanged: root._optionsRerun()
    onStartFailed: root._finishOptionsRefresh({ ok: false, error: root._startError })
  }

  function _absorb(text, isWrite, stateRead = false) {
    const showMessage = !stateRead || !messageUrgent || _errorFromRead
    var data = null
    try { data = JSON.parse(text) } catch (e) {}
    if (!data || typeof data !== "object" || Array.isArray(data)) {
      if (isWrite) refresh()
      if (showMessage) reportError("could not read the adapter", stateRead)
      return
    }
    // Index facts ride on state, search and reindex answers alike, failed or
    // not; take them before any branch returns.
    if (data.indexStale !== undefined) root.indexStale = data.indexStale
    if (data.index !== undefined) root.index = data.index
    if (data.userScope !== undefined) root.userScope = data.userScope
    if (isWrite && pendingDeclare
        && (data.ok !== true || data.name !== pendingDeclare.name || data.url !== pendingDeclare.ref))
      pendingDeclare = null
    if (data.ok === false) {
      root._absorbOptions(data.options, true)
      if (showMessage) root.reportError(String(data.error || data.message || "the adapter refused the request"), stateRead)
      return
    }
    if (data.rows !== undefined) {
      if (root.armedChannel !== "" && (root.tabName === "Find" || !data.rows[0] || data.rows[0].name !== root.armedChannel))
        root.disarmChannel()
      const first = root.results.length === 0
      root.changeRows(() => { root.results = data.rows })
      // The same question asked again keeps a confirmation only while its
      // package is still there and the warning still reads the same.
      if (root.armedAdd !== "") {
        const armed = root.rowAt(root.cursor), scope = root.armedAdd.split(":")[0]
        if (!armed || root.armedAdd !== scope + ":" + armed.name
            || root._addWarningFor(armed, scope) !== root._armedAddText) root.disarmChannel()
      }
      root._absorbOptions(data.options)
      if (root.tabName !== "Find" && first) root.cursor = 0
      return
    }
    // A state object, from `state` or from any writer -- recognised by
    // carrying the catalogue rather than by which command was run. reindex
    // answers {ok, indexStale, index, message} (and detail on failure), and absorbing
    // that as state emptied every tab until the menu was reopened.
    if (data.apps === undefined) {
      root._absorbOptions(data.options, true)
      if (showMessage && data.message) root.message = String(data.message)
      if (pendingDeclare && data.ok === true
          && data.name === pendingDeclare.name && data.url === pendingDeclare.ref) {
        var saved = pendingDeclare
        pendingDeclare = null
        if (saved.offers !== null && saved.offers.ok !== false) {
          inspected = Object.assign({}, saved.offers, { declaredAs: data.name })
          cursor = 0
          var mods = saved.offers.nixosModules || []
          if (showMessage && mods.length > 0) {
            var m = mods.indexOf("default") >= 0 ? "default" : mods[0]
            message = "declared " + data.name + ". To use it, add inputs." + data.name
                    + ".nixosModules." + attrName(m)
                    + " to the imports of the host that should have it -- this tool does not know which file that is"
          }
        }
        if (showMessage && saved.nonFlake)
          message = "declared " + data.name + " as a non-flake source -- use it as inputs."
                  + data.name + " (a path)"
      }
      if (isWrite) root.refresh()
      return
    }
    root.changeRows(() => { root.state = data })
    if (stateRead && messageUrgent && _errorFromRead) root.message = ""
    root._absorbOptions(data.optionsInfo)
    if (data.indexStale === false) { root._indexAuto = false; root.indexNote = "" }
    root._background()
    if (showMessage && data.message) root.message = String(data.message)
    if (isWrite) {
      root.refreshPending()
      if (root.tabName === "Find") root.runSearch()
    }
    root.cursor = Math.min(root.cursor, Math.max(0, root.count - 1))
    root.refreshed()
  }

  property AdapterProcess _pending: AdapterProcess {
    onExited: root._pendingRerun()
    onStartFailed: root._absorbPending(JSON.stringify({ ok: false, error: root._startError }))
    stdout: StdioCollector {
      onStreamFinished: root._absorbPending(text)
    }
  }

  // Invalidation and arming hang off this answer, not off refreshed():
  // _absorb emits refreshed() before the pending read has returned.
  function _absorbPending(text) {
    const previousHomeIssueReason = homeIssueReason
    _pendingAbsorbed = true
    var data
    try { data = JSON.parse(text) } catch (e) { data = null }
    if (data === null || typeof data !== "object") data = { ok: false }
    if (data.ok === true) {
      pendingData = data
      queued = (typeof data.total === "number") ? data.total : -1
      neverApplied = data.neverApplied === true
      queueError = ""
    } else {
      queued = -1
      queueError = data.error || "could not read the queue"
    }

    if (previousHomeIssueReason && !homeIssue && messageUrgent && message === previousHomeIssueReason)
      message = ""
    var refusal = queueError || homeIssueReason
      || (data.writing === true ? "a write is in progress -- try again in a moment" : "")
    if (armingState === "armed" && refusal) {
      disarm()
      reportError(refusal)
    }

    if (checkResult && checkResult.fingerprint && data.fingerprint
        && checkResult.fingerprint !== data.fingerprint)
      checkResult = null

    if (armingState === "reading" && _pendingRun >= _armWant) {
      if (refusal) {
        disarm()
        reportError(refusal)
      } else {
        var cr = checkResult
        armedPins = (cr && cr.verdict === "evaluates" && cr.fingerprint === data.fingerprint)
          ? cr.pins : data.pins
        armedFingerprint = data.fingerprint
        armingState = "armed"
        armedApply = armedKind
        var n = 0, fl = data.files || []
        for (var i = 0; i < fl.length; i++) if (fl[i].conflict) n++
        message = (armedKind === "terminal" ? "SHIFT+A again" : "a again")
          + " to rebuild: " + data.total + (data.total === 1 ? " change" : " changes")
          + (n ? " -- " + n + " edited in the flake" : "") + " -- any other key cancels"
        _applyArmTimer.restart()
      }
    } else if (armingState === "armed" && data.fingerprint !== armedFingerprint) {
      disarm()
      message = "the queue changed -- review it again"
    }
    _pendingRerun()
  }

  // Starting a running Process is a no-op, so a read asked for meanwhile
  // runs once this one has both exited and been absorbed.
  function _pendingRerun() {
    if (!_pendingAgain || _pending.running || !_pendingAbsorbed) return
    _pendingAgain = false
    _pendingStart()
  }

  function _pendingStart() {
    _pendingRun = _pendingWant
    _pendingAbsorbed = false
    _pending.launch([script, "pending"])
  }

  function refresh() {
    refreshPending()
    // A write changes what an option row says (set, current), so a search
    // on Find or Options is asked again rather than left showing the past.
    if (asksOptions && searching) runSearch()
    _readState()
  }

  function _readState() {
    if (_reader.running || !_readerAbsorbed) { _readerAgain = true; return }
    _readerAbsorbed = false
    _reader.launch([script, "state"])
  }

  function _readerRerun() {
    if (!_readerAgain || _reader.running || !_readerAbsorbed) return
    _readerAgain = false
    refresh()
  }

  function refreshPending() {
    _pendingWant++
    if (_pending.running || !_pendingAbsorbed) { _pendingAgain = true; return }
    _pendingStart()
  }

  // ---- the check -------------------------------------------------------

  property AdapterProcess _check: AdapterProcess {
    function finishCheck() {
      root.checkRunning = false
      if (root._afterCheck !== "") {
        var after = root._afterCheck
        root._afterCheck = ""
        if (after === "here") root._startApply(root._deferredArgs)
        else root._startTerminal(root._deferredArgs)
      }
    }
    onExited: finishCheck()
    onStartFailed: {
      if (root._checkRun === root._checkToken)
        root.checkResult = { verdict: "unknown", reason: root._startError }
      finishCheck()
    }
    stdout: StdioCollector {
      onStreamFinished: {
        if (root._checkRun !== root._checkToken) return
        var data = null
        try { data = JSON.parse(text) } catch (e) { data = null }
        if (data === null || typeof data !== "object" || data.ok === false)
          root.checkResult = { verdict: "unknown",
                               reason: (data && data.error) || "the check did not answer" }
        else {
          if (root.pendingData && data.fingerprint
              && (data.verdict === "evaluates" || data.verdict === "fails")
              && data.fingerprint !== root.pendingData.fingerprint)
            data.verdict = "superseded"
          root.checkResult = data
        }
      }
    }
  }

  function check(dry) {
    if (checkRunning || applying) return
    checkResult = null
    checkRunning = true
    _checkRun = ++_checkToken
    _check.launch(dry ? [script, "check", "--dry-run"] : [script, "check"])
  }

  function cancelCheck() {
    if (!checkRunning) return
    _checkToken++
    checkResult = null
    _check.running = false
  }

  // Typing is debounced, because a keystroke costs a grep over 138k rows
  // and the answer to a half-typed word is never the one wanted.
  property Timer _debounce: Timer {
    interval: 140
    onTriggered: root.runSearch()
  }

  function setQuery(q) {
    disarm()
    // Naming an input: the field holds the name, not a query or a ref.
    if (naming) { namingName = q; return }
    // On Flakes, a different ref is a different question: RETURN must never
    // act on what the field held before (#29).
    if (flakeTab && inspected !== null && (inspected.declaredAs ? q !== "" : q !== String(inspected.ref)))
      invalidateInspection()
    var changed = query.trim() !== q.trim()
    query = q
    cursor = 0
    if (indexTab && changed) {
      invalidateSearch()
      if (searching) {
        searchLoading = true
        _debounce.restart()
      }
    }
  }

  function invalidateSearch() {
    _searchGeneration++
    _searchAgain = false
    _debounce.stop()
    results = []
    searchLoading = false
    searchError = ""
  }

  function runSearch() {
    if (!indexTab || !searching) return
    if (_searcher.running || !_searchAbsorbed) { _searchAgain = true; return }
    _debounce.stop()
    _searchAbsorbed = false
    _searchRunGeneration = _searchGeneration
    _searchRequest++
    searchLoading = results.length === 0
    searchError = ""
    // `--` last, so a query starting with a dash is a query (#30).
    _searcher.command = [script, "search"].concat(
      tabName === "Find" ? ["--per-kind", "20"]
        : ["--kind", tabName === "Selection" ? "pkg" : "opt", "--limit", "60"],
      ["--", query.trim()])
    _searcher.running = true
  }

  function _settleSearch(text) {
    if (_searchAbsorbed) return
    _searchAbsorbed = true
    // Asked again since: on Find an answer from before a write is dropped, so
    // it cannot move or replace rows that are about to be right.
    if (_searchRunGeneration === _searchGeneration && !(_searchAgain && tabName === "Find")) {
      var data = null
      try { data = JSON.parse(text) } catch (e) {}
      searchLoading = false
      if (data && data.ok === true && Array.isArray(data.rows) && data.query === query.trim()) {
        _absorb(text, false)
      } else {
        disarmChannel()
        changeRows(() => { results = [] })
        searchError = String(data && data.error || "could not read search results")
      }
    }
    _searchRerun()
  }

  function _searchRerun() {
    if (!_searchAgain || _searcher.running || !_searchAbsorbed) return
    _searchAgain = false
    runSearch()
  }

  // True when the write started; false when one was already running.
  function write(args) {
    if (applying) { message = "an apply is running \u2014 wait for it to finish"; return false }
    if (busy) return false
    busy = true
    message = ""
    _writer.startWrite([script].concat(args))
    return true
  }

  // ---- the actions a key can reach ------------------------------------

  function activate() {
    var row = rowAt(cursor)
    // Before disarm(), which would forget the first press.
    if (packageRow()) { addPackage(row, "system"); return }
    disarm()
    if (!row) return
    if (row.scope === "user" && !userScope.available) {
      reportError(userScope.reason)
      return
    }
    if (viewOf(row) === "Options" && searching) return
    // A `.settings` row is not an app and has no enable to flip: it is the
    // attrset that configures one, and nixarchy-app-enable rightly refuses
    // it ("'firefox.settings' is not an app id"). Sending it anyway put
    // that refusal on screen as a desktop notification, which is a bug
    // here rather than there.
    if (row.settings === true) {
      root.message = "\u201c" + row.id + "\u201d configures "
        + String(row.id).replace(/\.settings$/, "")
        + " \u2014 edit it in " + (root.state.files ? root.state.files.apps : "apps.nix")
      return
    }
    switch (viewOf(row)) {
      case "Apps": write(["toggle", "app", row.id]); break
      case "Services": write(["toggle", "service", row.id]); break
      case "Selection": write(["pkg", "remove", "--scope", row.scope || "system", row.attr]); break
      case "Options": write(["opt", "remove", "--scope", row.scope || "system", row.path]); break
      case "Drafts": write(["draft", "undraft", row.name]); break
      case "Flakes":
        if (row.kind === "declared") inspectRow(row)
        else if (row.kind === "declare") { if (host && host.startNaming) host.startNaming() }
        else if (row.kind === "module" || row.kind === "package" || row.kind === "overlay") {
          var n = attrName(inspected.declaredAs || suggestInputName(inspected.ref))
          var line = row.kind === "module" ? "inputs." + n + ".nixosModules." + attrName(row.name)
                   : row.kind === "package" ? "inputs." + n + ".packages.${pkgs.stdenv.hostPlatform.system}." + attrName(row.name)
                   : "inputs." + n + ".overlays." + attrName(row.name)
          var where = row.kind === "module" ? "the host's imports"
                    : row.kind === "package" ? "environment.systemPackages" : "nixpkgs.overlays"
          message = line + " goes in " + where + " -- this tool does not know which file that is"
        }
        break
    }
  }

  // The nixpkgs search row under the cursor, or null.
  function packageRow() {
    const row = rowAt(cursor)
    return row && searching && viewOf(row) === "Selection" ? row : null
  }

  function addInUserScope() {
    var row = packageRow()
    if (!row) return
    if (!userScope.available) { reportError(userScope.reason); return }
    addPackage(row, "user")
  }

  function appOf(row) { return Rows.appOf(row) }

  // What the first press says, or "" when one press is enough.
  function addWarning(row, press) {
    const id = appOf(row)
    if (id !== "") {
      const app = (state.apps || []).find(a => a.id === id)
      // The catalogue's label ends "(Category)".
      return String(app && app.label || id).replace(/ \([^)]*\)$/, "")
        + " is in Apps, with its module and defaults. " + press + " again shows it there."
    }
    const flags = row.flags || [], why = []
    if (flags.indexOf("broken") >= 0)
      why.push(row.name + " is marked broken in nixpkgs, so the build will probably fail.")
    if (flags.indexOf("insecure") >= 0)
      why.push(row.name + " has known security problems, and Nix refuses it by default.")
    return why.length === 0 ? "" : why.concat(press + " again adds it anyway.").join(" ")
  }

  // The field follows, so what narrows the list can be seen and cleared.
  signal appShown(string id)
  function showApp(id) {
    showTab("Apps")
    appShown(id)
    setQuery(id)
    cursor = Math.max(0, rows().findIndex(r => r.id === id))
  }

  function _addWarningFor(row, scope) {
    return addWarning(row, scope === "user" ? "CTRL+RETURN" : scope === "other" ? "SHIFT+RETURN" : "RETURN")
  }

  // A pick with a warning takes two presses: the first says why, the second
  // adds it, or opens the app, whose bare package nixarchy always refuses.
  function addPackage(row, scope) {
    const key = scope + ":" + row.name, why = _addWarningFor(row, scope)
    if (why === "" || armedAdd !== key) disarm()
    if (why === "") { write(["pkg", "add", "--scope", scope, row.name]); return }
    if (armedAdd !== key) {
      _armedAddText = why
      armedAdd = key
      message = _armedAddText
      _channelArmTimer.restart()
      return
    }
    if (appOf(row) !== "") { disarm(); showApp(appOf(row)); return }
    if (busy || applying) {
      _armedAddText = applying ? "an apply is running \u2014 wait for it to finish"
                               : "another change is still running \u2014 press the key again in a moment"
      message = _armedAddText
      return
    }
    disarm()
    write(["pkg", "add", "--scope", scope, row.name])
  }

  // Holding RETURN down must not read as the second press.
  function ignoresHeldKey(key, held) {
    return held && armedAdd !== ""
      && (key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space)
  }

  // SHIFT+RETURN on a search row: the same add, from the other channel.
  //
  // Two presses, because the cost is invisible and large -- the two
  // channels share no store paths, so this brings a whole second closure
  // (nixarchy-doctor measures vlc at 1.5 GB). The first press says what
  // will happen; the second does it. Anything that moves the list disarms.
  //
  // It says the licence, broken and insecure status are NOT KNOWN rather than
  // showing the row's flags, because those flags are about a different
  // package: nixarchy-pkg-add probes the system's own nixpkgs (its :246)
  // and its other-channel branch returns before the flag block (:301-318)
  // -- so for this request there is no evidence, and borrowing the
  // default channel's would be a confident lie.
  function addFromOtherChannel() {
    var row = packageRow()
    if (!row) return
    if (appOf(row) !== "") { addPackage(row, "other"); return }
    if (armedAdd !== "") disarm()

    var mine = state.channel || "custom"
    var other = mine === "unstable" ? "stable"
              : mine === "stable"   ? "unstable" : ""

    // Nothing to arm: there is no "other" channel to name, and sending a
    // plain add from here would be the RETURN key under another name.
    if (other === "") {
      reportError(row.name + " -- cannot tell which channel this machine follows from "
        + (state.flakeDir || "the flake") + "/flake.nix, so there is no \"other\" channel"
        + " to add from -- RETURN adds it from this one")
      return
    }

    if (armedChannel === row.name) {
      disarmChannel()
      write(["pkg", "add", "--scope", "system", "--" + other, row.name])
      return
    }

    disarm()
    armedChannel = row.name
    _channelArmTimer.restart()
    message = row.name + " from the " + other + " channel."
      + " It brings its own closure: the two channels share no store paths,"
      + " even at the same version. unfree, broken and insecure are not known for that"
      + " channel. SHIFT+RETURN again to add it."
  }

  // Two presses, like the channel add: the first says what will happen,
  // the second does it. Anything that moves the list disarms.
  function armFlake(kind) {            // "remove" | "update"
    var row = rowAt(cursor)
    if (!flakeTab || !row || row.kind !== "declared") return false
    var key = kind + ":" + row.name
    if (armedFlake === key) {
      armedFlake = ""; message = ""
      var started = write(kind === "remove" ? ["flake", "remove", row.name]
                                            : ["flake", "update", row.name])
      if (!started && busy && !applying)
        message = "another change is still running -- try again"
      return started
    }
    disarm()
    if (kind === "update" && (row.follows || row.locked === false)) {
      message = row.name + (row.follows ? " follows " + row.follows + "; update that one"
                                        : " is not locked yet; the next apply locks it")
      return false
    }
    if (kind === "remove" && row.mine === false) {
      message = row.name + " was not declared by this tool -- edit flake.nix to remove it"
      return false
    }
    armedFlake = key
    message = kind === "remove"
      ? "remove " + row.name + " from flake.nix? SPACE again removes it, any other key cancels"
      : "update " + row.name + "? It changes what the next apply builds"
        + ((row.name === "nixpkgs" || row.name === "nixarchy") ? " -- the whole system" : "")
        + ". u again updates it, any other key cancels"
    return true
  }

  function keyCancelsFlakeArm(key) {
    return armedFlake !== "" && key !== Qt.Key_Space
      && !(armedFlake.indexOf("update:") === 0 && key === Qt.Key_U)
      && key !== Qt.Key_Shift && key !== Qt.Key_Control
      && key !== Qt.Key_Alt && key !== Qt.Key_Meta
      && key !== Qt.Key_Super_L && key !== Qt.Key_Super_R
  }

  // Ask what a flakeref contains. Nothing is written; `nix flake show`
  // needs no build, and this is the step that exists so a person can look
  // before they commit to running somebody else's build code.
  function inspect() {
    if (!flakeTab || query.length === 0) return
    if (_inspector.running) { message = "still reading the last flake -- try again in a moment"; return }
    pendingDeclare = null
    _inspectAs = ""
    inspecting = true
    _inspectRun = _inspectToken
    message = "looking at " + query + "\u2026"
    _inspector.launch([script, "flake", "show", query])
  }

  function inspectRow(row) {
    if (row.flake === false) { message = "not a flake: nothing to inspect"; return }
    if (row.follows) { message = "follows " + row.follows + ": inspect that one"; return }
    if (row.inspectable === false) { message = "cannot inspect this kind of input from here"; return }
    if (_inspector.running) { message = "still reading the last flake -- try again in a moment"; return }
    pendingDeclare = null
    _inspectAs = row.name
    inspecting = true
    _inspectRun = _inspectToken
    message = "looking at " + row.url + "\u2026"
    _inspector.launch([script, "flake", "show", row.url])
  }

  // Bumped whenever what is on screen stops being the question an
  // inspection in flight was asked: ESC, a tab change, an edited ref. A
  // result for an older question is dropped rather than drawn (#29).
  property int _inspectToken: 0
  property int _inspectRun: -1

  function invalidateInspection() {
    _inspectToken++
    inspected = null
    inspecting = false
  }

  property AdapterProcess _inspector: AdapterProcess {
    function failInspection(error) {
      if (!root.inspecting || root._inspectRun !== root._inspectToken) return
      root.inspecting = false
      root.reportError(error)
    }
    // An exit without an answer must clear "looking at…" too.
    onExited: function (exitCode, exitStatus) {
      Qt.callLater(function () {
        root._inspector.failInspection("could not read what that flake exposes")
      })
    }
    onStartFailed: failInspection(root._startError)
    stdout: StdioCollector {
      onStreamFinished: {
        if (root._inspectRun !== root._inspectToken) return
        root.inspecting = false
        try {
          var r = JSON.parse(text)
          if (root._inspectAs && r.ok === true) r.declaredAs = root._inspectAs
          root.inspected = r
          root.message = ""
        } catch (e) {
          root.inspected = null
          root.reportError("could not read what that flake exposes")
        }
        root.cursor = 0
        root.refreshed()
      }
    }
  }

  function suggestInputName(ref) { return Rows.suggestInputName(ref) }

  function attrName(s) { return Rows.attrName(s) }

  // Name mode: RETURN on "declare this as an input" puts the suggestion in
  // the field for the person to confirm or change. The adapter validates
  // whatever comes back; this only pre-fills it.
  property bool naming: false
  property bool namingNonFlake: false
  property string namingRef: ""
  property string namingName: ""

  // The suggestion to pre-fill, or null when there is nothing to name.
  function beginNaming() {
    namingNonFlake = false
    if (inspected === null || (inspected.ok === false && inspected.notFlake !== true)) return null
    namingNonFlake = inspected.ok === false
    namingRef = String(inspected.ref)
    namingName = suggestInputName(namingRef)
    naming = true
    return namingName
  }

  // True when the declaration started. A refusal (busy) keeps the name and
  // the inspection, where clearing them used to lose both.
  function declareAs(name, noFollows) {
    var args = ["flake", "add"].concat(namingNonFlake ? ["--no-flake"]
               : noFollows ? ["--no-follows"] : [], [String(name), namingRef])
    if (!write(args)) {
      // write() has already said why when an apply is running.
      if (!applying) message = "still writing \u2014 try again in a moment"
      return false
    }
    pendingDeclare = { name: String(name), ref: namingRef, offers: inspected, nonFlake: namingNonFlake }
    naming = false
    namingNonFlake = false
    invalidateInspection()
    return true
  }

  // Back to the inspection; the ref to put back in the field.
  function cancelNaming() {
    pendingDeclare = null
    naming = false
    namingNonFlake = false
    return namingRef
  }

  function clearInspection() {
    pendingDeclare = null
    if (inspected === null) return false
    invalidateInspection()
    message = ""
    cursor = 0
    refreshed()
    return true
  }

  // The footer's index line. `now` in ms (Date.now()), passed in so a test
  // can fix it.
  function indexLine(now, typing) {
    // While a search field has the keyboard, r is a letter.
    var r = (typing ? "\u2193 then " : "") + "r to "
    var ix = index
    if (reindexing) return (ix && ix.status === "missing" ? "building" : "rebuilding") + " the search index\u2026"
    var note = indexNote ? " \u2014 " + indexNote : ""
    if (!ix) return "index stale \u2014 " + r + "rebuild" + note
    if (ix.status === "missing") return "no search index \u2014 " + r + "build it" + note
    var parts = [typeof ix.builtAt === "number"
                 ? "index built " + _ago(now / 1000 - ix.builtAt)
                 : "index stale"]
    // The key first: the footer elides from the end, and the key is what to do.
    parts.push(r + "rebuild")
    if (indexNote) parts.push(indexNote)
    else if (ix.changed && ix.changed.length > 0) parts.push(_names(ix.changed) + " changed")
    return parts.join(" \u2014 ")
  }
  function _ago(s) {
    s = Math.max(0, s)
    if (s < 60) return "just now"
    var m = Math.floor(s / 60)
    if (m < 60) return m + (m === 1 ? " minute" : " minutes") + " ago"
    var h = Math.floor(m / 60)
    if (h < 48) return h + (h === 1 ? " hour" : " hours") + " ago"
    var d = Math.floor(h / 24)
    return d + (d === 1 ? " day" : " days") + " ago"
  }
  function _names(n) {
    if (n.length === 1) return n[0]
    if (n.length === 2) return n[0] + " and " + n[1]
    return n[0] + " and " + (n.length - 1) + " more"
  }

  function reindex() {
    if (reindexing) { message = "already rebuilding the index"; return false }
    message = "rebuilding the search index and reading your flake (may take several minutes)"
    _launchIndex(false)
    return true
  }

  function _launchIndex(quiet) {
    reindexing = true
    _reindexAnswered = false
    _reindexQuiet = quiet
    indexNote = ""
    _reindexer.launch([script, "reindex"].concat(quiet ? ["--auto"] : []))
  }

  // The one command here that changes the machine, and only ever on an
  // explicit key. Output is a build log: streamed as lines and drawn as
  // plain text, then one line wrapping the result in `nixarchyPkgApply`.
  property bool _applyDone: false

  function _logLine(text) {
    var log = root.applyLog.slice()
    log.push(text)
    // A rebuild prints a great deal and the card shows the end of it.
    if (log.length > 400) log = log.slice(log.length - 400)
    root.applyLog = log
  }

  property AdapterProcess _apply: AdapterProcess {
    function finishWithoutRecord(error) {
      if (root._applyDone) return
      root.applying = false
      root.applyOutcome = "unknown"
      if (error) root._logLine(error)
      root._logLine("\u2014 the apply ended without a result; see above \u2014")
      root.refresh()
    }
    stdout: SplitParser {
      onRead: function (line) {
        var trimmed = String(line)
        var done = null
        if (trimmed.indexOf("{\"nixarchyPkgApply\"") === 0) {
          try {
            var parsed = JSON.parse(trimmed).nixarchyPkgApply
            // Only the adapter's own record ends the apply. The log is a
            // build's output and nixpkgs builds print JSON; a line of it
            // shaped like a result used to end the apply, drop the rest of
            // the log and report a result nobody produced (#26).
            if (parsed && typeof parsed.ok === "boolean") done = parsed
          } catch (e) { done = null }
        }
        if (done !== null) {
          root._applyDone = true
          root.applying = false
          root.applyOutcome = done.ok ? "ok" : "failed"
          if (done.ok) root.message = String(done.message || "")
          else root.reportError(String(done.message || "the build failed"))
          // Into the log as well as the footer: the footer is hidden while
          // the log is up, so the result was never seen (#26).
          root._logLine(done.ok ? "\u2014 applied \u2014"
                                : "\u2014 failed: " + String(done.message || "") + " \u2014")
          // The system and its flake just changed: a new index if it needs
          // one, then the options, off to the side.
          if (done.ok) { root._indexAuto = false; root._optionsWanted = true }
          root.refresh()
          return
        }
        root._logLine(trimmed)
      }
    }
    // Give a late record one turn before ending the apply as unknown.
    onExited: function (exitCode, exitStatus) {
      Qt.callLater(function () {
        root._apply.finishWithoutRecord("")
      })
    }
    onStartFailed: finishWithoutRecord(root._startError)
  }

  function apply() {
    // Not while a writer is still running: nixarchy-apply would copy the
    // files as they were before the write, and the writer would then land
    // exactly that change back in the queue after the apply reported done.
    if (applying || busy) {
      message = busy ? "still writing \u2014 try again in a moment" : ""
      return
    }
    var args = [script, "apply"]
    for (var p in armedPins) args.push("--pin", p + "=" + armedPins[p])
    disarm()
    _applyDone = false
    applyOutcome = ""
    // Something on screen at once: evaluation can be silent for tens of
    // seconds before the first line of the build arrives.
    applyLog = ["starting rebuild\u2026  ESC stops watching; the build carries on"]
    logDetached = false
    applying = true
    message = ""
    if (checkRunning) { _afterCheck = "here"; _deferredArgs = args; cancelCheck() }
    else _startApply(args)
  }

  function _startApply(args) {
    _apply.launch(args)
  }

  // The same apply, in a terminal. The route for a host with no polkit
  // agent to answer pkexec, and for any apply that asks something this
  // panel cannot show -- it is a full terminal, so nixarchy-apply's own
  // questions and nh's password both have somewhere to go.
  property Process _applyTerm: Process {
    command: ["omarchy-launch-floating-terminal-with-presentation", "nixarchy-apply"]
  }

  // True when the terminal was started; the caller closes the menu only then,
  // so a refusal stays on screen.
  function applyInTerminal() {
    if (applying) { message = "an apply is running \u2014 wait for it to finish"; return false }
    if (busy) { message = "still writing \u2014 try again in a moment"; return false }
    var cmd = ["omarchy-launch-floating-terminal-with-presentation", "nixarchy-apply"]
    for (var p in armedPins) cmd.push("--expect-sha256=" + p + "=" + armedPins[p])
    disarm()
    if (checkRunning) { _afterCheck = "terminal"; _deferredArgs = cmd; cancelCheck() }
    else _startTerminal(cmd)
    return true
  }

  function _startTerminal(cmd) {
    _applyTerm.command = cmd
    _applyTerm.running = true
    terminalStarted()
  }

  // Detaching from the log leaves the build running: it is elevating,
  // downloading and switching a system, and killing it half way through is
  // never what someone reaching for ESC meant.
  function attachToLog() {
    if (!applying && applyLog.length === 0) return false
    logDetached = false
    return true
  }

  function detachFromLog() {
    logDetached = true
  }
}
