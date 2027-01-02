// The data layer, driven without a desktop.
//
// Every case here is a defect that shipped, not one invented to look
// thorough (#50). The stubs hand the model a canned answer or a death; the
// assertions are about what the MODEL did with it, never about what a stub
// produced.
import QtQuick
import QtTest

TestCase {
  name: "PkgModel"
  when: windowShown

  // The one singleton the shell owns; cleanup() puts it back between cases.
  property var m: PkgModel
  property var boundRows: m.rows()

  SignalSpy { id: optionWrites; target: m; signalName: "optionWritten" }
  SignalSpy { id: writeOutcomes; signalName: "outcome" }
  readonly property string startError: "the adapter could not be started"

  function optionResults() {
    return optionWrites.signalArguments.map(args => Array.from(args))
  }

  function cleanup() {
    writeOutcomes.target = null
    m.allTabs = true
    m._tabsFile.failWrites = false
    m._tabsFile.disk = ""
    if (m._writer.running) m._writer.complete("{}")
    if (m._optWriter.running) m._optWriter.complete("{}")
    m.busy = false
    m.reindexing = false
    m._reindexAnswered = false
    m._reindexer.running = false
    m._reindexer.command = []
    m._reindexQuiet = false
    m._indexAuto = false
    m.indexNote = ""
    m._optionsWanted = false
    m.state = ({})
    m.query = ""
    m.searchError = ""
    m._searchGeneration++
    m.applying = false
    m.applyLog = []
    m.applyOutcome = ""
    m.message = ""
    m.index = null
    m.indexStale = false
    m._apply.running = false
    m._applyTerm.running = false
    if (m.naming) m.cancelNaming()
    m.showTab("Apps")
    m.queued = -1
    m.pendingData = null
    m.queueError = ""
    m.checkResult = null
    m.checkRunning = false
    m.detailText = ""
    m.disarm()
    m.pendingDeclare = null
    m.armedFlake = ""
    m.inspected = null
    m.armingState = ""
    m._pendingWant = 0
    m._pendingRun = 0
    m._armWant = 0
    m._pendingAgain = false
    m._readerAgain = false
    m._readerAbsorbed = true
    m._optionsAgain = false
    m._optionsAbsorbed = true
    m._searchAgain = false
    m._searchAbsorbed = true
    m._pendingAbsorbed = true
    m._checkToken = 0
    m._checkRun = 0
    m._afterCheck = ""
    m._deferredArgs = []
    m.neverApplied = false
    m._pending.running = false
    m._check.running = false
    m._inspector.running = false
    m._inspector.command = []
    m._apply.command = []
    m.optionsSource = ""
    m.optionsStale = false
    m.optionsError = ""
    m.userScope = ({ available: false, reason: "user scope is not available yet" })
    m._optionsAuto = false
    m._optionsRefresh.running = false
    m._optionsRefresh.command = []
    m._reader.running = false
    m._writer.command = []
    m._optWriter.command = []
    m._reader.command = []
    m._searcher.running = false
  }

  function test_user_scope_package_identity_and_refusal() {
    m.state = { packages: [{ attr: "git", scope: "system" }, { attr: "git", scope: "user" }] }
    m.showTab("Selection")
    m.cursor = 1
    m.activate()
    compare(m.message, "user scope is not available yet")
    compare(m._writer.running, false)
    m.userScope = { available: true, reason: "" }
    m.activate()
    compare(m._writer.command.slice(1), ["pkg", "remove", "--scope", "user", "git"])
  }

  function test_user_scope_add_key() {
    m.showTab("Selection")
    m.query = "git"
    m.results = [{ name: "git", scope: "system" }]
    m.addInUserScope()
    compare(m._writer.running, false)
    compare(m.message, "user scope is not available yet")
    m.userScope = { available: true, reason: "" }
    m.addInUserScope()
    compare(m._writer.command.slice(1), ["pkg", "add", "--scope", "user", "git"])
  }

  function pend(o) {
    var d = { ok: true, total: 1, count: 1, fingerprint: "f1", writing: false,
              pins: { apps: "aa" }, files: [], changes: [], sources: {}, unpinned: { drafts: [] } }
    for (var k in o) d[k] = o[k]
    return JSON.stringify(d)
  }

  function test_reader_failed_start() {
    m._reader.failNextStart = true
    m.refresh()
    m._reader.failToStart()
    tryCompare(m, "message", startError)
    verify(m.messageUrgent)
    m.refresh()
    verify(m._reader.running)
    m._reader.deliver('{"ok":true,"apps":[{"id":"recovered"}]}')
    compare(m.state.apps[0].id, "recovered")
  }

  function test_reader_failed_start_after_previous_answer() {
    m.refresh()
    m.refresh()
    m._reader.failNextStart = true
    // The previous process is already stopped when its answer starts the
    // waiting read, but its exited signal comes after that answer.
    m._reader.running = false
    m._reader.feedAnswer('{"ok":true,"apps":[]}')
    verify(m._reader.running)
    m._reader.exited(0, 0)
    m._reader.failToStart()
    tryCompare(m, "message", startError)
    m.refresh()
    verify(m._reader.running)
    m._reader.deliver('{"ok":true,"apps":[{"id":"third"}]}')
    compare(m.state.apps[0].id, "third")
  }

  function test_reader_failed_start_keeps_existing_message_and_reruns() {
    m.message = "already on screen"
    m._reader.failNextStart = true
    m.refresh()
    m.refresh()
    m._reader.failToStart()
    tryCompare(m._reader, "running", true)
    compare(m.message, "already on screen")
    m._reader.deliver('{"ok":true,"apps":[]}')
  }

  function test_read_clears_its_own_error() {
    m._reader.failNextStart = true
    m.refresh()
    m._reader.failToStart()
    tryCompare(m, "message", startError)
    m.refresh()
    m._reader.deliver('{"ok":true,"apps":[]}')
    compare(m.message, "")
    verify(!m.messageUrgent)
  }

  function test_read_replaces_its_own_error() {
    m.refresh()
    m._reader.deliver("not json")
    compare(m.message, "could not read the adapter")
    m.refresh()
    m._reader.deliver('{"ok":false,"error":"a second error"}')
    compare(m.message, "a second error")
    verify(m.messageUrgent)
    m.refresh()
    m._reader.deliver('{"ok":true,"apps":[],"message":"could not read apps.nix"}')
    compare(m.message, "could not read apps.nix")
  }

  function test_unreadable_write_answer_refreshes_state_and_keeps_error() {
    // The same text a read may have left: the write's must still win.
    m.refresh()
    m._reader.deliver("not json")
    verify(m.write(["toggle", "app", "x"]))
    m._writer.complete('{"ok":tr', 1)
    tryCompare(m, "busy", false)
    verify(m._reader.running)
    m._reader.deliver('{"ok":true,"apps":[{"id":"changed"}],"message":"status message"}')
    compare(m.state.apps[0].id, "changed")
    compare(m.message, "could not read the adapter")
    verify(m.messageUrgent)
  }

  function test_pending_failed_start() {
    m._pending.failNextStart = true
    m.armApply("here")
    m._pending.failToStart()
    tryCompare(m, "queueError", startError)
    compare(m.armingState, "")
    compare(m.message, startError)
    m.armApply("here")
    verify(m._pending.running)
    m._pending.complete(pend({ total: 2 }))
    compare(m.queued, 2)
    compare(m.queueError, "")
    compare(m.armingState, "armed")
  }

  function test_options_refresh_failed_start() {
    m._optionsRefresh.failNextStart = true
    m.refreshOptions()
    m._optionsRefresh.failToStart()
    tryCompare(m, "optionsError", startError)
    verify(!m.optionsReading)
    m.refreshOptions()
    verify(m._optionsRefresh.running)
    m._optionsRefresh.deliver('{"ok":true,"source":"flake"}')
    compare(m.optionsSource, "flake")
    compare(m.optionsError, "")
  }

  function test_reindex_failed_start() {
    m._reindexer.failNextStart = true
    verify(m.reindex())
    m._reindexer.failToStart()
    tryCompare(m, "message", startError)
    verify(!m.reindexing)
    verify(m.reindex())
    m._reindexer.complete('{"ok":true,"message":"index rebuilt"}')
    compare(m.message, "index rebuilt")
    verify(!m.reindexing)
  }

  function test_check_failed_start() {
    m._check.failNextStart = true
    m.check(false)
    m._check.failToStart()
    tryCompare(m, "checkRunning", false)
    compare(m.checkResult, { verdict: "unknown", reason: startError })
    m.check(false)
    verify(m._check.running)
    m._check.complete('{"ok":true,"verdict":"evaluates"}')
    compare(m.checkResult.verdict, "evaluates")
  }

  function test_cancelled_check_failed_start_runs_deferred_apply() {
    m._check.failNextStart = true
    m.check(false)
    m.apply()
    tryCompare(m._apply, "running", true)
    verify(!m.checkRunning)
    compare(m.checkResult, null)
  }

  function test_inspector_failed_start() {
    m.showTab("Flakes")
    m.query = "path:/tool"
    m._inspector.failNextStart = true
    m.inspect()
    m._inspector.failToStart()
    tryCompare(m, "message", startError)
    verify(!m.inspecting)
    m.inspect()
    verify(m._inspector.running)
    m._inspector.complete('{"ok":true,"ref":"path:/tool"}')
    compare(m.inspected.ref, "path:/tool")
    compare(m.message, "")
  }

  function test_abandoned_inspection_failed_start_stays_silent() {
    m._inspector.failNextStart = true
    m.inspectRow({ name: "tool", url: "path:/tool" })
    m._inspector.failToStart()
    m.invalidateInspection()
    m.message = ""
    wait(1)
    compare(m.message, "")
    verify(!m.inspecting)
  }

  function test_apply_failed_start() {
    m._apply.failNextStart = true
    m.apply()
    m._apply.failToStart()
    tryCompare(m, "applyOutcome", "unknown")
    verify(!m.applying)
    verify(m.applyLog.some(line => line.includes(startError)))
    m.apply()
    verify(m._apply.running)
    m._apply.complete('{"nixarchyPkgApply":{"ok":true,"message":"applied"}}')
    compare(m.applyOutcome, "ok")
    verify(!m.applying)
  }

  function test_unanswered_write_refreshes_state_and_keeps_error() {
    verify(m.write(["toggle", "app", "x"]))
    m._writer.complete(null, 1)
    tryCompare(m, "busy", false)
    var error = "the adapter ended without answering (exit 1); nothing is known to be written"
    compare(m.message, error)
    verify(m._reader.running)
    m._reader.deliver('{"ok":true,"apps":[{"id":"changed"}],"message":"status message"}')
    compare(m.state.apps[0].id, "changed")
    compare(m.message, error)
    verify(m.messageUrgent)
  }

  // #59: a write must not start while an apply holds the lock.
  function test_write_refused_while_applying() {
    m.applying = true
    compare(m.write(["toggle", "app", "x"]), false)
    compare(m.writeOption(["x", "opt", "set"], "p.q", "user"), false)
    verify(m.message.indexOf("apply is running") >= 0, "it says why")
    compare(m.busy, false, "and does not become busy")
  }

  // #59: a refused flake declaration keeps the apply's reason.
  function test_declare_during_apply_keeps_the_reason() {
    m.applying = true
    compare(m.declareAs("x"), false)
    verify(m.message.indexOf("apply is running") >= 0, "not 'still writing'")
  }

  // #59: reindex writes only the cache, so an apply does not block it.
  function test_reindex_not_refused_while_applying() {
    m.applying = true
    compare(m.reindex(), true)
    compare(m.reindexing, true)
    compare(m.busy, false, "reindex does not occupy the writer")
  }

  function test_write_during_reindex_starts() {
    compare(m.reindex(), true)
    compare(m.write(["toggle", "app", "x"]), true)
  }

  function test_second_reindex_refused() {
    compare(m.reindex(), true)
    compare(m.reindex(), false)
    compare(m.message, "already rebuilding the index")
  }

  function test_reindex_answer_sets_index_stale() {
    m.indexStale = true
    m._reader.running = false
    m._absorb(JSON.stringify({ok:true, indexStale:false, message:"index rebuilt"}), false)
    compare(m.indexStale, false)
    compare(m._reader.running, false)
  }

  function test_reindex_death_is_reported() {
    m.reindex()
    m._reindexer.finish(1)
    compare(m.reindexing, false)
    verify(m.message.indexOf("ended without answering") >= 0)
    verify(m.messageUrgent)
  }

  function test_reindex_answer_unblocks() {
    m.reindex()
    m._reindexer.deliver(JSON.stringify({ok:true, indexStale:false, message:"index rebuilt"}))
    m._reindexer.finish(0)
    compare(m.reindexing, false)
    compare(m.indexStale, false)
    compare(m.message, "index rebuilt")
  }

  // #59: the terminal apply must not start under a running write.
  function test_terminal_apply_refused_while_busy() {
    verify(m.write(["toggle", "app", "x"]))
    compare(m.applyInTerminal(), false, "so the menu stays open")
    compare(m._applyTerm.running, false)
    verify(m.message.indexOf("still writing") >= 0, "it says why")
  }

  // A state answer and a rows answer are told apart by shape, not by which
  // command was run. reindex answers {ok, indexStale, message} and nothing
  // else, and absorbing that as state used to empty every tab (#26).
  function test_adapter_failures_keep_their_urgency() {
    m._absorb("null", false)
    compare(m.message, "could not read the adapter")
    verify(m.messageUrgent)
    m._absorb(JSON.stringify({ok:false, message:"index rebuild failed"}), false)
    compare(m.message, "index rebuild failed")
    verify(m.messageUrgent)
    m._absorb(JSON.stringify({ok:true, message:"index rebuilt"}), false)
    verify(!m.messageUrgent)
  }

  function test_absorb_dispatches_by_shape() {
    m._absorb(JSON.stringify({ ok: true, apps: [{ id: "a" }], services: [] }), false)
    compare(m.state.apps.length, 1, "a state answer becomes the catalogue")

    m._absorb(JSON.stringify({ ok: true, rows: [{ name: "x" }] }), false)
    compare(m.results.length, 1, "a rows answer becomes results")
    compare(m.state.apps.length, 1, "and must NOT overwrite the catalogue")

    m._absorb(JSON.stringify({ ok: true, indexStale: false, message: "index rebuilt" }), false)
    compare(m.state.apps.length, 1, "nor may an answer carrying neither")
  }

  function test_index_line_texts() {
    var now = 1793659612000
    compare(m.indexLine(now), "index stale \u2014 r to rebuild")
    m.index = { status: "missing", builtAt: null, changed: null }
    compare(m.indexLine(now), "no search index \u2014 r to build it")
    compare(m.indexLine(now, true), "no search index \u2014 \u2193 then r to build it", "in the field r is a letter")
    m.index = { status: "stale", builtAt: now / 1000 - 14 * 86400,
                changed: ["nixpkgs"] }
    compare(m.indexLine(now), "index built 14 days ago \u2014 r to rebuild \u2014 nixpkgs changed")
    m.index.changed = ["nixpkgs", "options"]
    compare(m.indexLine(now), "index built 14 days ago \u2014 r to rebuild \u2014 nixpkgs and options changed")
    m.index.changed = ["nixpkgs", "options", "app list", "flatpaks", "new-package row"]
    compare(m.indexLine(now), "index built 14 days ago \u2014 r to rebuild \u2014 nixpkgs and 4 more changed")
    m.index.changed = null
    compare(m.indexLine(now), "index built 14 days ago \u2014 r to rebuild")
    m.index.builtAt = null
    compare(m.indexLine(now), "index stale \u2014 r to rebuild")
  }

  function test_index_line_ages() {
    var now = 1793659612000
    var cases = [
      [30, "just now"], [60, "1 minute ago"], [3600, "1 hour ago"],
      [47 * 3600, "47 hours ago"], [14 * 86400, "14 days ago"],
      [-10, "just now"]
    ]
    for (var i = 0; i < cases.length; i++) {
      m.index = { status: "stale", builtAt: now / 1000 - cases[i][0], changed: null }
      compare(m.indexLine(now), "index built " + cases[i][1] + " \u2014 r to rebuild")
    }
  }

  function test_absorb_takes_index_from_any_answer() {
    var stale = { status: "stale", builtAt: 1793659612, changed: ["nixpkgs"] }
    m._absorb(JSON.stringify({ ok: false, indexStale: true, index: stale, error: "x" }), false)
    compare(m.message, "x")
    compare(m.indexStale, true)
    compare(m.index.status, "stale")
    compare(m.index.changed[0], "nixpkgs")

    var fresh = { status: "fresh", builtAt: 1793659612, changed: null }
    m._absorb(JSON.stringify({ ok: true, indexStale: false, index: fresh,
                               message: "index rebuilt" }), false)
    compare(m.message, "index rebuilt")
    compare(m.indexStale, false)
    compare(m.index.status, "fresh")
  }

  // #43: a mode must not outlive the tab it belongs to. Left behind, naming
  // sent every keystroke into the input name and turned RETURN into a
  // declare against a ref from the tab the user had already left.
  function test_setTab_abandons_naming() {
    m._absorb(JSON.stringify({ ok: true, apps: [], services: [] }), false)
    m.inspected = { ref: "path:/tmp/x", ok: true, nixosModules: ["default"] }
    var suggested = m.beginNaming()
    verify(suggested !== null, "naming must start from an inspection")
    compare(m.naming, true)

    var abandoned = 0
    function onAbandoned() { abandoned++ }
    m.namingAbandoned.connect(onAbandoned)
    m.showTab("Services")
    m.namingAbandoned.disconnect(onAbandoned)

    compare(m.naming, false, "changing tab must cancel naming")
    compare(abandoned, 1, "and must say it was abandoned, not cancelled by ESC")
  }

  // The same signal must NOT fire for the ESC path: Menu.qml puts the
  // flakeref back in the field there, on purpose (#43).
  function test_cancelNaming_is_not_an_abandonment() {
    m.inspected = { ref: "path:/tmp/y", ok: true, nixosModules: ["default"] }
    m.beginNaming()
    compare(m.naming, true)

    var abandoned = 0
    function onAbandoned() { abandoned++ }
    m.namingAbandoned.connect(onAbandoned)
    m.cancelNaming()
    m.namingAbandoned.disconnect(onAbandoned)

    compare(m.naming, false)
    compare(abandoned, 0, "ESC cancels without abandoning -- the field keeps the ref")
  }

  function test_declare_keeps_inspection_across_read_and_quotes_module() {
    m.showTab("Flakes")
    m.inspected = { ref: "path:/tmp/x", ok: true, nixosModules: ["odd.${name}"] }
    m.beginNaming()
    compare(m.declareAs("tool"), true)
    compare(m.inspected, null)
    m._reader.deliver(JSON.stringify({ ok: true, apps: [], services: [] }))
    verify(m.pendingDeclare !== null, "a read cannot consume the pending declaration")
    m._writer.complete(JSON.stringify({ ok: true, name: "tool", url: "path:/tmp/x", message: "declared" }))
    compare(m.pendingDeclare, null)
    compare(m.inspected.declaredAs, "tool")
    var rows = m.flakeRows()
    compare(rows.filter(function (r) { return r.kind === "declare" }).length, 0)
    compare(rows.filter(function (r) { return r.kind === "module" })[0].label,
            "inputs.tool.nixosModules.odd.${name}")
    compare(m.message, 'declared tool. To use it, add inputs.tool.nixosModules."odd.\\${name}" to the imports of the host that should have it -- this tool does not know which file that is')
  }

  function test_new_inspection_discards_pending_declare() {
    m.showTab("Flakes")
    m.inspected = { ref: "path:/tmp/old", ok: true, nixosModules: ["default"] }
    m.beginNaming()
    verify(m.declareAs("old"))
    m.setQuery("path:/tmp/new")
    m.inspect()
    compare(m.pendingDeclare, null)
    m._inspector.deliver(JSON.stringify({ ref: "path:/tmp/new", ok: true, nixosModules: ["new"] }))
    m._writer.complete(JSON.stringify({ ok: true, name: "old", url: "path:/tmp/old", message: "declared" }))
    compare(m.inspected.ref, "path:/tmp/new")
    compare(m.inspected.declaredAs, undefined)
  }

  function test_declare_late_answer_after_tab_switch() {
    m.showTab("Flakes")
    m.inspected = { ref: "path:/tmp/x", ok: true, nixosModules: ["default"] }
    m.beginNaming()
    compare(m.declareAs("tool"), true)
    m.query = "old"
    m.results = [{ name: "old" }]
    m.showTab("Selection")
    compare(m.query, "")
    compare(m.results.length, 0)
    compare(m.pendingDeclare, null)
    m._writer.complete(JSON.stringify({ ok: true, name: "tool", url: "path:/tmp/x", message: "declared" }))
    compare(m.inspected, null)
    compare(m.message, "declared")
  }

  function test_other_write_cannot_claim_pending_declaration() {
    m.showTab("Flakes")
    m.inspected = { ref: "path:/tmp/x", ok: true, nixosModules: ["default"] }
    m.beginNaming()
    compare(m.declareAs("tool"), true)
    m._writer.complete(JSON.stringify({ ok: true, name: "tool", url: "path:/tmp/other", message: "other write" }))
    compare(m.pendingDeclare, null)
    compare(m.inspected, null)
    compare(m.message, "other write")
  }

  // #43: search and state shared one Process, and assigning .command while
  // it was already running is a no-op -- so a reindex or an apply finishing
  // during a search silently dropped its state read.
  function searchReply(query, name) {
    return JSON.stringify({ ok: true, query: query, rows: name ? [{ name: name }] : [] })
  }

  function test_search_new_query_has_no_actionable_rows() {
    m.showTab("Selection")
    m.setQuery("git")
    m.runSearch()
    m._searcher.deliver(searchReply("git", "git"))
    m.setQuery("ripgrep")
    verify(m.searchLoading)
    compare(m.rowAt(0), null)
    m.activate()
    verify(!m._writer.running)
    m.runSearch()
    m._searcher.deliver(searchReply("ripgrep", "ripgrep"))
    compare(m.rowAt(0).name, "ripgrep")
  }

  function test_search_discards_stale_replies_across_tabs_and_query_reuse() {
    m.showTab("Options")
    m.setQuery("git")
    m.runSearch()
    m.showTab("Selection")
    m.setQuery("git")
    m.runSearch()
    m._searcher.deliver(searchReply("git", "programs.git.enable"))
    compare(m.rowAt(0), null)
    compare(m._searcher.command[3], "pkg")
    m.setQuery("")
    m.setQuery("git")
    m.runSearch()
    m._searcher.deliver(JSON.stringify({ ok: false, error: "stale", userScope: { available: true } }))
    compare(m.searchError, "")
    compare(m.userScope.available, false)
    m._searcher.deliver(searchReply("git", "git"))
    compare(m.rowAt(0).name, "git")
  }

  function test_search_exit_and_stdout_in_both_orders() {
    m.showTab("Selection")
    m.setQuery(" git ")
    m.runSearch()
    compare(m._searcher.command.slice(-1)[0], "git")
    m._searcher.deliver(searchReply("git", "git"))
    m._searcher.finish(0)
    wait(0)
    compare(m.rowAt(0).name, "git")
    m.runSearch()
    compare(m.rowAt(0).name, "git", "same-question refresh keeps rows")
    m._searcher.finish(0)
    m._searcher.stdout.feed(searchReply("git", null))
    wait(0)
    compare(m.rowAt(0), null)
    compare(m.searchError, "")
    compare(m.searchLoading, false)
  }

  function test_search_exit_without_output_releases_a_waiting_query() {
    m.showTab("Selection")
    m.setQuery("git")
    m.runSearch()
    m._searcher.running = false // Quickshell does not emit exited on a failed start.
    tryCompare(m, "searchLoading", false)
    verify(m.searchError.length > 0)
    m.setQuery("gitui")
    m.runSearch()
    m.setQuery("ripgrep")
    m.runSearch()
    m._searcher.finish(1)
    tryVerify(function () { return m._searcher.running })
    m._searcher.deliver(searchReply("ripgrep", "ripgrep"))
    compare(m.rowAt(0).name, "ripgrep")
  }

  function test_search_and_state_are_separate_processes() {
    verify(m._reader !== m._searcher, "they must not be the same object")
    m.refresh()
    compare(m._reader.running, true, "refresh occupies the reader")
    m.showTab("Selection")
    m.setQuery("git")
    m.runSearch()
    compare(m._searcher.running, true, "and a search still starts on its own channel")
    compare(m._reader.running, true, "without disturbing the read in flight")
  }

  // ---- Find (#128) ----------------------------------------------------
  function findRows(query, results) {
    m.showTab("Find"); m.setQuery(query)
    m.state = { apps: [{ id: "chromium", label: "Chromium (Browser)" }, { id: "chrome", label: "Chrome (Browser)" },
                       { id: "chrome.settings", label: "chrome.settings", settings: true }, { id: "vlc", label: "VLC (Media)" }],
                services: [{ id: "chrome-remote", label: "chrome-remote" }] }
    m.results = results
    return m.rows()
  }
  function test_find_groups_in_a_fixed_order() {
    var rows = findRows("chrome", [{ kind: "pkg", name: "chromedriver" }, { kind: "opt", name: "programs.chrome.enable" }])
    compare(rows.map(r => r.section + ":" + (r.id || r.name)),
            ["Apps:chrome", "Services:chrome-remote", "Options:programs.chrome.enable", "Packages:chromedriver"])
    compare(rows.map(r => m.viewOf(r)), ["Apps", "Services", "Options", "Selection"])
  }
  function test_find_recommends_the_app_of_a_package() {
    var rows = findRows("video", [{ kind: "pkg", name: "vlc", flags: ["curated:vlc"] }, { kind: "pkg", name: "vlc-bin", flags: ["curated:vlc"] },
                                  { kind: "pkg", name: "gone", flags: ["curated:gone"] }])
    compare(rows.map(r => r.id || r.name), ["vlc", "vlc", "vlc-bin", "gone"], "added once, though its name does not match")
    compare(rows.map(r => r.recommended === true), [true, false, false, false])
    rows = findRows("chrom", [{ kind: "pkg", name: "google-chrome", flags: ["curated:chrome"] }])
    compare(rows.map(r => (r.id || r.name) + (r.recommended ? "*" : "")), ["chromium", "chrome*", "chrome-remote", "google-chrome"])
  }
  function test_find_is_empty_until_something_is_typed() { compare(findRows("", []).length, 0) }
  function test_find_asks_for_both_kinds_at_once() {
    findRows("git", []); m.runSearch()
    compare(m._searcher.command.slice(1), ["search", "--per-kind", "20", "--", "git"])
  }

  function test_refresh_reruns_an_option_search() {
    m.showTab("Options")
    m.setQuery("mtr")
    m._searcher.running = false
    m._searcher.command = []
    m.refresh()
    compare(m._searcher.running, true)
    verify(m._searcher.command.indexOf("opt") >= 0, "the Options search is asked again")
    m._searcher.running = false
  }

  function test_write_outcome_data() {
    var cases = []
    for (var writer of ["general", "option"])
      for (var order of ["answer first", "end first", "late answer", "silent", "blank", "failed start"])
        cases.push({ tag: writer + " - " + order, option: writer === "option", order: order })
    return cases
  }

  function verifyWriteBlocked() {
    verify(m.busy)
    compare(m.write(["toggle", "app", "other"]), false)
    compare(m.writeOption(["x", "opt", "remove"], "other.path", "system"), false)
    m.apply()
    compare(m.applying, false)
    compare(m._apply.running, false)
    compare(m.applyInTerminal(), false)
    compare(m._applyTerm.running, false)
  }

  function test_write_outcome(d) {
    var process = d.option ? m._optWriter : m._writer
    writeOutcomes.target = process
    writeOutcomes.clear()
    optionWrites.clear()
    if (d.option) verify(m.writeOption(["x", "opt", "set"], "p.q", "user"))
    else verify(m.write(["toggle", "app", "x"]))

    var answer = JSON.stringify({ ok: true, message: "written", apps: [], services: [] })
    var ok = d.order === "answer first" || d.order === "end first"
    var error = ""
    if (d.order === "answer first") {
      process.feedAnswer(answer)
      verifyWriteBlocked()
      process.complete(null)
    } else if (d.order === "failed start") {
      process.failToStart()
      error = "the adapter could not be started"
    } else {
      var code = d.order === "silent" ? 3 : 0
      process.complete(d.order === "blank" ? " \t\n" : null, code)
      if (d.order === "end first") {
        verifyWriteBlocked()
        process.feedAnswer(answer)
      } else {
        error = "the adapter ended without answering (exit " + code + ")"
      }
    }
    if (error) error += "; nothing is known to be written"
    tryCompare(m, "busy", false)
    if (d.option) compare(optionResults(), [["p.q", "user", ok, error]])
    if (ok || !d.option) compare(m.message, ok ? "written" : error)

    if (d.order === "late answer") {
      var pending = m._pendingWant
      process.feedAnswer(answer)
      compare(m._pendingWant, pending + 1, "a late answer refreshes disk state once")
      if (d.option) compare(optionWrites.count, 1)
      else compare(m.message, error)
    }
    wait(1)
    compare(writeOutcomes.count, 1)
    verify(d.option ? m.writeOption(["x", "opt", "set"], "p.q", "user")
                    : m.write(["toggle", "app", "x"]))
  }

  function test_option_write_restarted_from_busy_changed() {
    optionWrites.clear()
    verify(m.writeOption(["x", "opt", "set"], "first.path", "user"))
    var started = false
    function restart() {
      if (!m.busy && !started)
        started = m.writeOption(["x", "opt", "set"], "next.path", "system")
    }
    m.busyChanged.connect(restart)
    try {
      m._optWriter.complete(null)
      m._optWriter.feedAnswer('{"ok":true}')
      verify(started)
      wait(1)
      verify(m.busy)
      verify(m._optWriter.running)
      compare(optionResults(), [["first.path", "user", true, ""]])
      m._optWriter.complete('{"ok":false,"error":"refused"}')
      compare(optionResults(), [["first.path", "user", true, ""],
                                ["next.path", "system", false, "refused"]])
      compare(m.busy, false)
    } finally {
      m.busyChanged.disconnect(restart)
    }
  }

  // ---- #60: the queue is what apply will copy ----------------------

  function test_queue_unknown_before_any_answer() { compare(m.queued, -1) }

  function test_error_answer_is_unknown() {
    m._pending.deliver(JSON.stringify({ ok: false, error: "boom" }))
    compare(m.queued, -1)
    compare(m.queueError, "boom")
  }

  function test_zero_total_stays_zero() {
    m._pending.deliver(pend({ total: 0 }))
    compare(m.queued, 0)
  }

  function test_home_issue_prevents_both_apply_routes_data() {
    return [
      { tag: "panel refusal", kind: "here", status: "blocked", reason: "home.nix is owned by alice" },
      { tag: "terminal refusal", kind: "terminal", status: "blocked", reason: "home.nix is owned by alice" },
      { tag: "panel unknown", kind: "here", status: "unknown", reason: "no usable answer" },
      { tag: "terminal blind", kind: "terminal", status: "unknown", reason: "this nixarchy cannot say who owns home.nix" }
    ]
  }

  function test_home_issue_prevents_both_apply_routes(data) {
    var issue = { status: data.status, reason: data.reason }
    m.showTab("Queue")
    verify(!m.armApply(data.kind))
    m._pending.deliver(pend({ homeIssue: issue, changes: [{ marker: "pkg:git", change: "added", file: "apps" }] }))
    compare(m.queued, 1)
    compare(m.queueRows()[0].detail, issue.reason)
    verify(m.queueRows()[1].text.startsWith("git"))
    compare(m.armingState, "")
    compare(m.message, issue.reason)
    verify(m.messageUrgent)
    verify(!m.armApply(data.kind))
    m._pending.deliver(pend({ homeIssue: null }))
    compare(m.armingState, "armed")
    m.refreshPending()
    m._pending.deliver(pend({ homeIssue: issue }))
    compare(m.armingState, "")
    compare(m.message, issue.reason)
  }

  function test_slow_queue_read_has_its_own_timeout() {
    verify(!m.armApply("here"))
    compare(m._applyArmTimer.interval, 15000)
    m._pending.deliver(pend({ homeIssue: { status: "blocked", reason: "" } }))
    compare(m.armingState, "")
    verify(m.message.includes("Home Manager"))
    verify(!m.armApply("here"))
    m._pending.deliver(pend({}))
    compare(m.armingState, "armed")
    compare(m._applyArmTimer.interval, 5000)
  }

  function test_arming_reads_afresh_then_confirms() {
    compare(m.armApply("here"), false)
    compare(m.armingState, "reading")
    m._pending.deliver(pend({}))
    compare(m.armingState, "armed")
    compare(m.armedApply, "here")
    compare(m.armedPins.apps, "aa")
    verify(m.message.indexOf("1 change") >= 0, m.message)
    compare(m.armApply("here"), true)
    compare(m.armedPins.apps, "aa", "pins survive the confirming press")
  }

  function test_old_run_does_not_arm() {
    m.refreshPending()
    compare(m._pending.running, true)
    m.armApply("here")
    m._pending.deliver(pend({}))
    compare(m.armingState, "reading", "an answer from before the press must not arm")
    m._pending.finish(0)
    m._pending.deliver(pend({}))
    compare(m.armingState, "armed")
  }

  function test_changed_queue_disarms() {
    m.armApply("here")
    m._pending.deliver(pend({}))
    m._pending.deliver(pend({ fingerprint: "f2" }))
    compare(m.armingState, "")
    verify(m.message.indexOf("the queue changed") >= 0)
  }

  function test_arming_reads_afresh_when_queue_unknown() {
    var bad = JSON.stringify({ ok: false, error: "an earlier write was interrupted (x)" })
    m._pending.deliver(bad)
    compare(m.armApply("here"), false)
    compare(m.armingState, "reading")
    m._pending.deliver(bad)
    compare(m.armingState, "")
    compare(m.message, "an earlier write was interrupted (x)")
  }

  function test_armed_then_interrupted_says_why() {
    m.armApply("here")
    m._pending.deliver(pend({}))
    compare(m.armingState, "armed")
    m._pending.deliver(JSON.stringify({ ok: false, error: "an earlier write was interrupted (x)" }))
    compare(m.armingState, "")
    compare(m.message, "an earlier write was interrupted (x)")
  }

  function test_armed_then_writing_disarms() {
    m.armApply("here")
    m._pending.deliver(pend({}))
    compare(m.armingState, "armed")
    m._pending.deliver(pend({ writing: true }))
    compare(m.armingState, "")
    compare(m.message, "a write is in progress -- try again in a moment")
  }

  function test_queue_error_is_one_note_row() {
    m._pending.deliver(pend({ changes: [{ kind: "app", id: "x", path: "a", detail: "d" }] }))
    m.checkResult = { verdict: "evaluates", fingerprint: "f1" }
    m._pending.deliver(JSON.stringify({ ok: false, error: "an earlier write was interrupted (x)" }))
    var r = m.queueRows()
    compare(r.length, 1)
    compare(r[0].kind, "note")
    compare(r[0].text, "an earlier write was interrupted (x)")
  }

  function test_apply_sends_the_frozen_pins() {
    m.armApply("here")
    m._pending.deliver(pend({ pins: { apps: "abc" } }))
    compare(m.armApply("here"), true)
    m.apply()
    compare(m._apply.command.join(" "), m.script + " apply --pin apps=abc")
    compare(m.armedKind, "")
    compare(Object.keys(m.armedPins).length, 0)
  }

  function test_draft_only_change_clears_check() {
    m._pending.deliver(pend({}))
    m.checkResult = { verdict: "evaluates", fingerprint: "f1" }
    m._pending.deliver(pend({ fingerprint: "f2" }))
    compare(m.checkResult, null)
  }

  function test_stale_check_is_superseded() {
    m._pending.deliver(pend({}))
    m.checkRunning = true
    m._check.deliver(JSON.stringify({ ok: true, verdict: "evaluates", fingerprint: "old" }))
    compare(m.checkResult.verdict, "superseded")
  }

  function test_cancelled_check_drops_its_result() {
    m.check(false)
    m.cancelCheck()
    m._check.deliver(JSON.stringify({ ok: true, verdict: "evaluates", fingerprint: "f1" }))
    m._check.finish(0)
    compare(m.checkResult, null)
    compare(m.checkRunning, false)
  }

  // The real Process may report the exit before stdout is read.
  function test_cancelled_check_drops_a_late_result() {
    m.check(false)
    m.cancelCheck()
    m._check.finish(0)
    m._check.deliver(JSON.stringify({ ok: true, verdict: "evaluates", fingerprint: "f1" }))
    compare(m.checkResult, null)
  }

  function test_check_result_after_exit_still_counts() {
    m.check(false)
    m._check.finish(0)
    m._check.deliver(JSON.stringify({ ok: true, verdict: "evaluates", fingerprint: "" }))
    compare(m.checkResult.verdict, "evaluates")
    compare(m.queueRows()[0].verdict, "evaluates")
  }

  // Only a verdict about a known selection can be out of date.
  function test_unknown_check_is_not_superseded() {
    m._pending.deliver(pend({}))
    m.check(false)
    m._check.deliver(JSON.stringify({ ok: true, verdict: "unknown", reason: "r", fingerprint: "old" }))
    compare(m.checkResult.verdict, "unknown")
    m.cancelCheck(); m._check.finish(0)
    m.check(false)
    m._check.deliver(JSON.stringify({ ok: true, verdict: "evaluates", fingerprint: "" }))
    compare(m.checkResult.verdict, "evaluates")
  }

  // Exit before stdout: the rerun must wait for the answer, or the old
  // answer would be counted as the fresh read.
  function test_exit_before_answer_does_not_arm_on_the_old_read() {
    m.refreshPending()
    m.armApply("here")
    m._pending.finish(0)
    compare(m.armingState, "reading")
    m._pending.deliver(pend({}))
    compare(m.armingState, "reading", "the old read must not arm")
    compare(m._pendingRun, m._armWant, "and the fresh read has started")
    m._pending.deliver(pend({}))
    compare(m.armingState, "armed")
  }

  function test_row_texts() {
    m._pending.deliver(pend({
      total: 5,
      writing: true,
      sources: { apps: "/c/apps.nix" },
      changes: [
        { marker: "app:foo", file: "apps", line: "x", change: "on", lineNo: 3 },
        { marker: "app:bar", file: "apps", line: "y", change: "off", lineNo: null },
        { marker: "service:baz", file: "services", line: "z", change: "modified", lineNo: null } ],
      files: [
        { file: "packages/foo.nix", label: "packages/foo.nix", status: "new", unmarked: 0,
          hunk: "h", conflict: "blocks", explained: false, path: "/c/packages/foo.nix" },
        { file: "advanced", label: "advanced.nix", status: "modified", unmarked: 2,
          hunk: "", conflict: "overwrite", explained: false, path: "/c/advanced.nix" } ],
      unpinned: { drafts: ["packages/foo.nix"] } }))
    var t = m.queueRows().map(function (r) { return r.text })
    verify(t.indexOf("foo on (apps.nix:3)") >= 0, t.join("|"))
    verify(t.indexOf("bar off (apps.nix)") >= 0, t.join("|"))
    verify(t.indexOf("baz changed (services.nix)") >= 0, t.join("|"))
    verify(t.indexOf("packages/foo.nix: new") >= 0, t.join("|"))
    verify(t.indexOf("advanced.nix: 2 lines changed") >= 0, t.join("|"))
    verify(t.indexOf("packages/foo.nix was edited in the flake -- apply will stop") >= 0, t.join("|"))
    verify(t.indexOf("advanced.nix was edited in the flake -- apply will keep a copy and overwrite it") >= 0, t.join("|"))
    verify(t.indexOf("a write is in progress or was interrupted -- the queue may be out of date") >= 0)
    verify(t.indexOf("not pinned: the flake's own files, and drafts: packages/foo.nix") >= 0, t.join("|"))
    compare(m.queueRows()[t.indexOf("foo on (apps.nix:3)")].path, "/c/apps.nix")
    m.checkResult = { verdict: "fails", summary: "bad", at: { file: "a.nix", line: 4 } }
    compare(m.queueRows()[0].text, "fails: bad (a.nix:4, as checked)")
  }

  function test_tab_counts() {
    m.state = { packages: [{}, {}] }
    compare(m.tabCount(3), "2")
    m.showTab("Selection"); m.query = "x"
    m.results = [{}, {}, {}, {}, {}]
    compare(m.tabCount(3), "2", "a search does not change the selection's count")
    m.query = ""
    m.state = { packages: [] }
    compare(m.tabCount(3), "0")
    m.state = {}
    compare(m.tabCount(3), "")
    m.queued = 3
    compare(m.tabCount(7), "3")
    m.queued = 0
    compare(m.tabCount(7), "")
    m.queued = -1; m.queueError = ""
    compare(m.tabCount(7), "")
    m.queueError = "boom"
    compare(m.tabCount(7), "?")
    compare(m.tabCount(0), "")
    compare(m.tabCount(4), "")
    m.results = []
  }

  function test_catalogue_search_all_words_and_blank_query() {
    var rows = [{ id: "alpha", label: "Beta", category: "tools" },
                { id: "alpha", label: "Gamma", category: "tools" }]
    m.query = "b a"
    compare(m.filtered(rows).length, 1)
    compare(m.filtered(rows)[0].label, "Beta")
    m.query = "   "
    compare(m.searching, false)
    compare(m.filtered(rows).length, 2)
  }

  // #75: whatever shrank the rows, the cursor must still name a row.
  function test_cancel_check_clamps_cursor() {
    m.showTab("Queue")
    m._pending.deliver(pend({ changes: [ { marker: "app:a", change: "on", file: "apps", line: "x" },
                                         { marker: "app:b", change: "on", file: "apps", line: "y" } ] }))
    m.checkResult = null
    m.checkRunning = true
    m.cursor = m.count - 1
    m.cancelCheck()
    m._check.finish(143)
    verify(m.cursor <= m.count - 1, "cursor " + m.cursor + " of " + m.count)
  }

  function test_naming_clamps_cursor() {
    m.showTab("Flakes")
    m.inspected = { ref: "path:/tmp/z", ok: true, nixosModules: ["a", "b", "c"] }
    m.cursor = m.count - 1
    verify(m.cursor >= 2)
    m.beginNaming()
    compare(m.cursor, 0)
  }

  function test_catalogue_rows_group_and_settings_last() {
    m.state = { apps: [{ id: "a", category: "A" }, { id: "b", category: "B" },
                       { id: "c", category: "A" },
                       { id: "s.settings", category: "A", settings: true }] }
    m.showTab("Apps")
    compare(m.rows().map(function (r) { return r.id }).join(), "a,c,b,s.settings")
    compare(m.rows().map(function (r) { return r.section }).join("|"),
            "A|A|B|settings \u2014 edit in apps.nix")
    compare(m.rowAt(3).settings, true)
    m.cursor = 3
    m.activate()
    verify(m.message.indexOf("configures") >= 0, "it explains instead of toggling")
    compare(m.busy, false, "and starts no write")

    m.state = { apps: [{ id: "x", category: "constructor" }, { id: "y", category: "__proto__" },
                       { id: "z", category: "constructor" }] }
    compare(m.rows().map(function (r) { return r.id }).join(), "x,z,y")
    compare(m.rows().map(function (r) { return r.section }).join("|"),
            "constructor|constructor|__proto__")
  }

  // ---- #62: where the option list came from ------------------------

  function test_search_reports_the_option_source() {
    m._absorb(JSON.stringify({ ok: true, indexStale: false, query: "x", rows: [],
      options: { source: "system", stale: false } }), false)
    compare(m.optionsSource, "system")
    compare(m.optionsStatus, "options: system manual")
    m._absorb(JSON.stringify({ ok: true, indexStale: false, query: "x", rows: [],
      options: { source: "flake", stale: false } }), false)
    compare(m.optionsStatus, "", "a fresh flake read needs no footer text")
  }

  function test_state_reads_optionsInfo_not_options() {
    // `options` in a state answer is the rows set in apps.nix: an array.
    m._absorb(JSON.stringify({ ok: true, apps: [], services: [], packages: [], options: [],
      optionsInfo: { source: "flake", stale: false } }), false)
    compare(m.optionsSource, "flake")
  }

  function test_stale_cache_refreshes_once_per_session() {
    var st = JSON.stringify({ ok: true, apps: [], services: [], packages: [], options: [],
      optionsInfo: { source: "flake", stale: true } })
    m._absorb(st, false)
    compare(m.optionsStale, true)
    compare(m._optionsRefresh.command.join(" "), m.script + " options refresh")
    compare(m._optionsRefresh.running, true)
    compare(m.optionsStatus, "options: reading your flake\u2026")
    m._optionsRefresh.deliver(JSON.stringify({ ok: true, source: "flake" }))
    compare(m.optionsStale, false, "the refresh answer clears it")
    m._absorb(st, false)
    compare(m._optionsRefresh.running, false, "not again in the same session")
  }

  function test_refresh_failure_shows_its_error() {
    m.refreshOptions()
    m._optionsRefresh.deliver(JSON.stringify({ ok: false, error: "timed out after 5 minutes" }))
    compare(m.optionsError, "timed out after 5 minutes")
    compare(m.optionsStatus, "options: timed out after 5 minutes")
    m._optionsRefresh.deliver(JSON.stringify({ ok: true, source: "flake" }))
    compare(m.optionsError, "", "a later good read clears it")
  }

  function test_search_and_state_keep_refresh_error_until_success() {
    m.refreshOptions()
    m._optionsRefresh.deliver(JSON.stringify({ ok: false, error: "eval failed" }))
    m._absorb(JSON.stringify({ ok: true, query: "git", rows: [],
      options: { source: "flake", stale: false } }), false)
    m._absorb(JSON.stringify({ ok: true, apps: [], services: [], packages: [], options: [],
      optionsInfo: { source: "flake", stale: false } }), false)
    compare(m.optionsError, "eval failed")
    m._absorb(JSON.stringify({ ok: true, indexStale: false,
      options: { ok: true, source: "flake", stale: false } }), false)
    compare(m.optionsError, "", "a successful reindex refresh clears it")
  }

  function test_refresh_repeats_visible_option_search() {
    m.showTab("Options")
    m.setQuery("git")
    m.runSearch()
    m._searcher.deliver(JSON.stringify({ ok: true, query: "git", rows: [{ name: "old cache" }] }))
    m.results = [{ name: "old cache" }]
    m.refreshOptions()
    m._optionsRefresh.deliver(JSON.stringify({ ok: true, source: "flake" }))
    compare(m._searcher.running, true)
    compare(m._searcher.command[m._searcher.command.length - 1], "git")
  }

  function test_refresh_queues_option_search_already_in_flight() {
    m.showTab("Options")
    m.setQuery("git")
    m.runSearch()
    m.refreshOptions()
    m._optionsRefresh.deliver(JSON.stringify({ ok: true, source: "flake" }))
    compare(m._searchAgain, true)
    m._searcher.deliver(JSON.stringify({ ok: true, query: "git", rows: [{ name: "old cache" }] }))
    compare(m._searcher.running, true, "a fresh search follows the old answer")
    compare(m._searcher.command[m._searcher.command.length - 1], "git")
  }

  function test_post_apply_refreshes_rerun_after_inflight_reads() {
    m.refresh()
    m.refreshOptions()
    m._apply.stdout.feed('{"nixarchyPkgApply":{"ok":true,"message":"applied"}}')
    compare(m._readerAgain, true)
    compare(m._optionsWanted, true)
    m._reader.deliver(JSON.stringify({ ok: true, apps: [], services: [], packages: [], options: [] }))
    m._optionsRefresh.deliver(JSON.stringify({ ok: true, source: "flake" }))
    compare(m._reader.running, true, "state runs again after the first answer")
    compare(m._optionsRefresh.running, true, "options run again after the first answer")
  }

  function test_reindex_shows_options_reading_without_false_eta() {
    m.reindex()
    verify(m.optionsReading)
    compare(m.optionsStatus, "options: reading your flake\u2026")
    verify(m.message.indexOf("45 s") < 0)
    m._reindexer.finish(0)
    compare(m.optionsReading, false)
  }

  function test_reindex_answer_carries_the_options_result() {
    m._absorb(JSON.stringify({ ok: true, indexStale: false, message: "index rebuilt",
      options: { ok: false, error: "no flake at /etc/nixos" } }), false)
    compare(m.optionsError, "no flake at /etc/nixos")
  }

  function test_apply_can_reattach_after_exiting_without_a_result() {
    m.apply()
    m.detachFromLog()
    m._apply.finish(1)
    tryCompare(m, "applying", false)
    compare(m.applyOutcome, "unknown")
    verify(m.buildStatus.includes("ended without a result"))
    verify(m.attachToLog())
    verify(m.showingLog)
  }

  function test_successful_apply_refreshes_options() {
    m._apply.stdout.feed('{"nixarchyPkgApply":{"ok":false,"message":"nope"}}')
    readState("fresh")
    compare(m._optionsRefresh.running, false, "not after a failed apply")
    m._apply.stdout.feed('{"nixarchyPkgApply":{"ok":true,"message":"applied"}}')
    readState("fresh")
    compare(m._optionsRefresh.running, true)
    compare(m._optionsRefresh.command.join(" "), m.script + " options refresh")
  }

  // ---- the index rebuilds itself (#148) ---------------------------------

  // Answers the state read under way, or a new one, as the adapter would.
  function readState(status, more) {
    if (!m._reader.running) m.refresh()
    m._reader.deliver(JSON.stringify(Object.assign({
      ok: true, apps: [], services: [], packages: [], flakeFound: true,
      indexStale: status !== "fresh", index: { status: status, builtAt: null, changed: null },
      optionsInfo: { source: "flake", stale: false }
    }, more || {})))
  }
  function autoRuns() { return m._reindexer.running && m._reindexer.command.slice(1).join(" ") === "reindex --auto" }
  function answerIndex(o) { m._reindexer.complete(JSON.stringify(o)) }
  readonly property var rebuilt: ({ ok: true, indexStale: false, index: { status: "fresh" }, message: "index rebuilt" })
  readonly property var refused: ({ ok: false, indexStale: true, index: { status: "stale" }, error: "less than 6 GiB of memory is free" })

  function test_auto_index_starts_only_when_needed_data() {
    return [{ tag: "stale", starts: true }, { tag: "missing", starts: true }, { tag: "fresh", starts: false }]
  }
  function test_auto_index_starts_only_when_needed(row) {
    readState(row.tag)
    compare(autoRuns(), row.starts)
    compare(m.reindexing, row.starts)
    compare(m.message, "")
    compare(m.optionsReading, false, "this rebuild does not read the options")
  }

  function test_auto_index_waits_for_an_apply() {
    m.applying = true
    readState("stale")
    verify(!m._reindexer.running)
    m._apply.stdout.feed('{"nixarchyPkgApply":{"ok":false,"message":"nope"}}')
    readState("stale")
    verify(autoRuns())
  }

  function test_auto_index_waits_for_an_options_read() {
    m.refreshOptions()
    readState("stale")
    verify(!m._reindexer.running)
    m._optionsRefresh.feedAnswer('{"ok":true,"source":"flake"}')
    verify(!m._reindexer.running, "the process has not ended")
    m._optionsRefresh.running = false
    verify(autoRuns())
  }

  function test_auto_index_leaves_a_manual_rebuild_alone() {
    m.reindex()
    readState("stale")
    compare(m._reindexer.command.slice(1), ["reindex"])
  }

  function test_r_during_an_auto_rebuild() {
    readState("stale")
    compare(m.reindex(), false)
    compare(m.message, "already rebuilding the index")
    verify(autoRuns())
  }

  function test_options_follow_the_index() {
    readState("stale", { optionsInfo: { source: "flake", stale: true } })
    verify(autoRuns())
    verify(!m._optionsRefresh.running)
    answerIndex(rebuilt)
    readState("fresh", { optionsInfo: { source: "flake", stale: true } })
    verify(m._optionsRefresh.running)
    verify(!m._reindexer.running)
  }

  function test_options_follow_a_refused_rebuild() {
    readState("stale", { optionsInfo: { source: "flake", stale: true } })
    answerIndex(refused)
    readState("stale", { optionsInfo: { source: "flake", stale: true } })
    verify(m._optionsRefresh.running)
  }

  function test_options_never_read_data() {
    return [{ tag: "with a flake", found: true }, { tag: "without a flake", found: false }]
  }
  function test_options_never_read(row) {
    const s = { flakeFound: row.found, optionsInfo: { source: "system", stale: false } }
    readState("fresh", s)
    compare(m._optionsRefresh.running, row.found)
    if (!row.found) return
    m._optionsRefresh.complete('{"ok":false,"error":"no"}')
    readState("fresh", s)
    verify(!m._optionsRefresh.running, "one try")
  }

  function test_auto_index_failure_is_not_repeated() {
    readState("stale")
    answerIndex(refused)
    compare(m.indexNote, "less than 6 GiB of memory is free")
    verify(m._reader.running, "a state read follows")
    readState("stale")
    verify(!m._reindexer.running)
    compare(m.indexNote, "less than 6 GiB of memory is free")
    readState("fresh")
    compare(m.indexNote, "")
    readState("stale")
    verify(autoRuns(), "a new update is a new reason")
  }

  function test_auto_index_dies_or_cannot_start() {
    readState("stale")
    m._reindexer.finish(1)
    compare(m.reindexing, false)
    verify(m.indexNote.includes("exit 1"), m.indexNote)
    compare(m.message, "")
    m._indexAuto = false
    m._reindexer.failNextStart = true
    readState("stale")
    m._reindexer.failToStart()
    tryCompare(m, "indexNote", startError)
    compare(m.reindexing, false)
    compare(m.message, "")
    readState("stale")
    verify(!m._reindexer.running)
  }

  // The apply ends first, or the rebuild does. Either way the index of the
  // system before the apply does not count as the new one.
  function test_apply_during_an_auto_rebuild_data() {
    return [{ tag: "apply ends first", applyFirst: true }, { tag: "rebuild ends first", applyFirst: false }]
  }
  function test_apply_during_an_auto_rebuild(row) {
    const applied = '{"nixarchyPkgApply":{"ok":true,"message":"applied"}}'
    readState("stale")
    m.applying = true
    if (row.applyFirst) {
      m._apply.stdout.feed(applied)
      readState("stale")
      answerIndex(rebuilt)
    } else {
      answerIndex(rebuilt)
      readState("fresh")
      m._apply.stdout.feed(applied)
    }
    verify(!m._reindexer.running)
    readState("stale")
    verify(autoRuns())
  }

  function test_auto_index_keeps_what_is_on_screen_data() {
    return [{ tag: "rebuilt", end: () => answerIndex(rebuilt) },
            { tag: "refused", end: () => answerIndex(refused) },
            { tag: "no start", end: () => m._reindexer.failToStart() }]
  }
  function test_auto_index_keeps_what_is_on_screen(row) {
    m._reindexer.failNextStart = row.tag === "no start"
    readState("stale")
    m.reportError("that package is broken")
    m._armedAddText = m.message
    m.armedAdd = "x"
    row.end()
    wait(0)
    compare(m.message, "that package is broken")
    verify(m.messageUrgent)
    compare(m.armedAdd, "x")
    m.armedAdd = ""
  }

  // The first index: a search refused for want of it is asked again, whether
  // its answer comes before or after the rebuild's.
  function test_first_index_repeats_the_search_data() {
    return [{ tag: "Options, answered before", tab: "Options", late: false },
            { tag: "Options, answered after", tab: "Options", late: true },
            { tag: "Selection, answered before", tab: "Selection", late: false },
            { tag: "Selection, answered after", tab: "Selection", late: true }]
  }
  function test_first_index_repeats_the_search(row) {
    const none = JSON.stringify({ ok: false, error: "no search index yet" })
    readState("missing")
    m.showTab(row.tab)
    m.query = "git"
    m.runSearch()
    if (!row.late) {
      m._searcher.deliver(none)
      verify(m.searchProblem.includes("building the search index"), m.searchProblem)
    }
    answerIndex(rebuilt)
    if (row.late) m._searcher.deliver(none)
    verify(m._searcher.running)
    m._searcher.deliver(JSON.stringify({ ok: true, query: "git", rows: [{ name: "git" }], indexStale: false }))
    compare(m.results.length, 1)
    compare(m.searchProblem, "")
  }

  // Rows from the old index carry its warnings. They are asked for again, and
  // the cursor stays on its package.
  function test_rebuild_refreshes_the_warnings_on_screen_data() {
    return [{ tag: "Selection" }, { tag: "Find" }]
  }
  function test_rebuild_refreshes_the_warnings_on_screen(row) {
    readState("stale")
    searchFor(row.tag, [{ kind: "pkg", name: "git", flags: [] }, { kind: "pkg", name: "gitui", flags: [] }])
    m.cursor = 1
    answerIndex(rebuilt)
    verify(m._searcher.running)
    readState("fresh")
    m._searcher.deliver(JSON.stringify({ ok: true, query: "git", indexStale: false, rows: [
      { kind: "pkg", name: "git-new", flags: [] }, { kind: "pkg", name: "git", flags: [] }, { kind: "pkg", name: "gitui", flags: ["insecure"] }] }))
    compare(m.rowAt(m.cursor).name, "gitui")
    m.activate()
    verify(m.message.includes("security"), m.message)
    verify(!m._writer.running)
  }

  function test_refused_rebuild_does_not_search_again() {
    readState("stale")
    searchFor("Find", [{ kind: "pkg", name: "git", flags: [] }])
    answerIndex(refused)
    verify(!m._searcher.running)
  }

  function test_rebuild_keeps_a_confirmation_that_still_holds_data() {
    return [{ tag: "same warning", flags: ["broken"], keeps: true },
            { tag: "another warning", flags: ["broken", "insecure"], keeps: false },
            { tag: "no warning", flags: [], keeps: false }]
  }
  function test_rebuild_keeps_a_confirmation_that_still_holds(row) {
    readState("stale")
    searchFor("Find", [{ kind: "pkg", name: "git", flags: ["broken"] }])
    m.cursor = 0
    m.activate()
    compare(m.armedAdd, "system:git")
    answerIndex(rebuilt)
    m._searcher.deliver(JSON.stringify({ ok: true, query: "git", indexStale: false, rows: [{ kind: "pkg", name: "git", flags: row.flags }] }))
    compare(m.armedAdd !== "", row.keeps)
    compare(m.message !== "", row.keeps)
  }

  function searchFor(tab, rows) {
    m.showTab(tab)
    m.query = "git"
    m.runSearch()
    m._searcher.deliver(JSON.stringify({ ok: true, query: "git", indexStale: true, rows: rows }))
  }

  function test_background_work_resumes_after_an_apply_without_a_result() {
    m.apply()
    readState("stale")
    verify(!m._reindexer.running)
    m._apply.finish(1)
    tryCompare(m, "applying", false)
    verify(m._reader.running, "the end of the apply asks for the state")
    readState("stale")
    verify(autoRuns())
  }

  function test_auto_index_without_an_answer_says_so() {
    readState("stale")
    m._reindexer.complete("", 0)
    verify(m.indexNote.includes("without answering"), m.indexNote)
  }

  function test_index_texts_while_rebuilding() {
    m.index = { status: "stale", builtAt: 1, changed: null }
    m.reindexing = true
    compare(m.indexLine(2000), "rebuilding the search index\u2026")
    m.index = { status: "missing" }
    compare(m.indexLine(2000), "building the search index\u2026")
    m.reindexing = false
    m.indexNote = "no memory"
    compare(m.indexLine(2000), "no search index \u2014 r to build it \u2014 no memory")
    m.searchError = "no search index yet"
    compare(m.searchProblem, "no search index yet \u2014 no memory")
    m.index = { status: "stale", builtAt: null, changed: ["nixpkgs"] }
    compare(m.indexLine(2000), "index stale \u2014 r to rebuild \u2014 no memory")
    compare(m.searchProblem, "no search index yet")
  }

  // ---- five tabs, or all (#149) ------------------------------------------

  function shownTabs() { return m.tabs.filter((t, i) => m.tabShown(i)).join(" ") }

  function test_five_tabs_until_asked() {
    m._tabsFile.disk = ""
    m._readTabs()
    compare(shownTabs(), "Find Apps Services Selection Queue")
    m._tabsFile.disk = "nonsense\n"
    m._readTabs()
    compare(m.allTabs, false)
    m.setAllTabs(true)
    compare(shownTabs(), m.tabs.join(" "))
  }

  function test_steps_go_past_hidden_tabs() {
    m.allTabs = false
    m.showTab("Selection")
    m.stepTab(1); compare(m.tabName, "Queue")
    m.stepTab(1); compare(m.tabName, "Queue", "the end stays the end")
    m.stepTab(-1); compare(m.tabName, "Selection")
    m.showTab("Find")
    m.stepTab(-1); compare(m.tabName, "Find")
    m.allTabs = true
    m.showTab("Selection")
    m.stepTab(1); compare(m.tabName, "Options")
  }

  function test_showing_and_hiding_leaves_the_tab_alone() {
    m.allTabs = false
    m.showTab("Queue")
    m.pendingData = { changes: [{ path: "/a" }, { path: "/b" }, { path: "/c" }], files: [] }
    m.query = "x"
    const at = m.cursor = Math.max(0, Math.min(1, m.count - 1)), tab = m.tab
    for (var on of [true, false]) {
      m.setAllTabs(on)
      compare(m.tab, tab); compare(m.tabName, "Queue"); compare(m.query, "x"); compare(m.cursor, at)
    }
  }

  function test_hiding_the_current_tab_goes_to_find() {
    m.showTab("Flakes")
    m.inspected = { ok: true, ref: "github:a/b" }
    m.beginNaming()
    verify(m.naming)
    m.setAllTabs(false)
    compare(m.tabName, "Find")
    verify(!m.naming)
  }

  function test_a_hidden_tab_asked_for_by_name_is_shown() {
    m.allTabs = false
    m.showTab("Options")
    compare(m.tabName, "Options")
    compare(m.allTabs, true)
  }

  function test_the_choice_is_remembered() {
    m.setAllTabs(false)
    m.setAllTabs(true)
    m.allTabs = false
    m._readTabs()
    compare(m.allTabs, true, "the last press counts")
    m.setAllTabs(false)
    m.allTabs = true
    m._readTabs()
    compare(m.allTabs, false)
    verify(m._tabsFile.path.endsWith("/nixarchy/pkg-tabs"))
  }

  function test_a_choice_that_cannot_be_saved_says_so() {
    m.setAllTabs(false)
    m._tabsFile.failWrites = true
    m.setAllTabs(true)
    compare(m.allTabs, true)
    verify(m.messageUrgent)
    verify(m.message.includes("remember"), m.message)
  }

  // What only the hidden tab can do is one press away.
  function test_a_part_written_option_is_removed_after_showing_all() {
    m.state = { options: [{ path: "a.b", set: false, scope: "user" }] }
    m.userScope = { available: true, reason: "" }
    m.allTabs = false
    m.setAllTabs(true)
    m.showTab("Options")
    compare(m.rowAt(0).path, "a.b")
    m.activate()
    compare(m._writer.command.slice(1), ["opt", "remove", "--scope", "user", "a.b"])
  }

  function test_setTab_clears_the_search() {
    m.showTab("Selection")
    m.query = "x"
    m.results = [{ name: "x" }]
    m.showTab("Selection")
    compare(m.query, "x")
    compare(m.results.length, 1)
    m.showTab("Options")
    compare(m.query, "")
    compare(m.results.length, 0)
  }

  function test_flake_with_no_inputs_has_only_the_head_row() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true, flakes: [] }
    compare(m.flakeRows().length, 1)
    compare(m.flakeRows()[0].kind, "head")
  }

  function test_declared_return_inspects_under_its_name() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true, flakes:
      [{ name: "t", url: "path:/t", mine: true, locked: true, inspectable: true, flake: true }] }
    m.cursor = 1
    m.activate()
    compare(m._inspector.command, [m.script, "flake", "show", "path:/t"])
    m._inspector.deliver(JSON.stringify({ ok: true, ref: "path:/t", nixosModules: [] }))
    compare(m.inspected.declaredAs, "t")
    compare(m.flakeRows()[0].label, "inputs.t = path:/t")
  }

  function test_declared_inspection_updates_bound_rows() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true, flakes:
      [{ name: "tool", url: "path:/t", mine: true, locked: true, inspectable: true, flake: true }] }
    m.cursor = 1
    m.activate()
    m._inspector.deliver(JSON.stringify({ ok: true, ref: "path:/t", nixosModules: ["default"] }))
    tryCompare(boundRows[0], "label", "inputs.tool = path:/t")
    compare(boundRows.filter(function (r) { return r.kind === "declare" }).length, 0)
    compare(boundRows.filter(function (r) { return r.kind === "module" })[0].label,
            "inputs.tool.nixosModules.default")
  }

  function test_typing_ref_discards_declared_inspection() {
    m.showTab("Flakes")
    m.inspected = { ok: true, ref: "path:/old", declaredAs: "tool", nixosModules: ["default"] }
    m.setQuery("path:/new")
    compare(m.inspected, null)
  }

  function test_declared_inspection_waits_for_previous_process() {
    m.showTab("Flakes")
    m.setQuery("path:/a")
    m.inspect()
    m.clearInspection()
    m.state = { flakeDir: "/f", flakeFound: true, flakes:
      [{ name: "b", url: "path:/b", mine: true, locked: true, inspectable: true, flake: true }] }
    m.cursor = 1
    m.activate()
    compare(m.message, "still reading the last flake -- try again in a moment")
    compare(m._inspector.command.slice(1), ["flake", "show", "path:/a"])
  }

  function test_flake_rows_and_lines() {
    m.showTab("Flakes")
    m.inspected = { ok: true, ref: "path:/t", declaredAs: "foo.bar", nixosModules: ["foo.bar"],
                    packages: ["same"], overlays: ["same"], otherCount: 1 }
    var rows = m.flakeRows()
    compare(rows.filter(function (r) { return r.kind === "declare" }).length, 0)
    compare(rows.filter(function (r) { return r.kind === "package" }).length, 1)
    compare(rows[2].label, "same (package)")
    compare(rows[3].label, "same (overlay)")
    m.cursor = 1
    m.activate()
    verify(m.message.indexOf('inputs."foo.bar".nixosModules."foo.bar"') >= 0)
    m.cursor = 2
    m.activate()
    verify(m.message.indexOf('inputs."foo.bar".packages.${pkgs.stdenv.hostPlatform.system}.same') >= 0)
    m.cursor = 3
    m.activate()
    verify(m.message.indexOf('inputs."foo.bar".overlays.same') >= 0)
    compare(m.attrName("foo.bar"), '"foo.bar"')
    compare(m.attrName("same"), "same")
  }

  function test_unowned_input_cannot_be_removed_but_can_be_updated() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true, flakes:
      [{ name: "t", url: "path:/t", mine: false, locked: true, inspectable: true, flake: true }] }
    m.cursor = 1
    compare(m.armFlake("remove"), false)
    compare(m.armFlake("update"), true)
  }

  function test_follows_input_cannot_be_updated() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true, flakes:
      [{ name: "t", follows: "nixpkgs", mine: false, locked: true }] }
    m.cursor = 1
    compare(m.armFlake("update"), false)
    verify(m.message.indexOf("follows nixpkgs") >= 0)
  }

  function test_non_flake_can_be_declared() {
    m.showTab("Flakes")
    m.inspected = { ok: false, notFlake: true, ref: "path:/plain", message: "no flake.nix" }
    compare(m.flakeRows().filter(function (r) { return r.kind === "declare" })[0].label,
            "declare this as a non-flake source")
    compare(m.beginNaming(), "plain")
    verify(m.namingNonFlake)
    verify(m.declareAs("x"))
    compare(m._writer.command.slice(1), ["flake", "add", "--no-flake", "x", "path:/plain"])
    m._writer.complete(JSON.stringify({ ok: true, name: "x", url: "path:/plain" }))
    m.inspected = { ok: false, ref: "path:/broken" }
    compare(m.beginNaming(), null)
  }

  function test_declare_without_follows() {
    m.showTab("Flakes")
    m.inspected = { ok: true, ref: "path:/tool", nixosModules: [] }
    m.beginNaming()
    verify(m.declareAs("x", true))
    compare(m._writer.command.slice(1), ["flake", "add", "--no-follows", "x", "path:/tool"])
  }

  function test_armFlake_updates_on_second_press() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true,
                flakes: [{ name: "t", url: "path:/t", locked: true }] }
    m.cursor = 1
    verify(m.armFlake("update"))
    verify(m.armFlake("update"))
    compare(m._writer.command.slice(1), ["flake", "update", "t"])
  }

  function test_armFlake_removes_on_the_second_press() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true,
                flakes: [{ name: "a", url: "u" }, { name: "b", url: "v" }] }
    m.cursor = 1                     // row 0 is the directory head
    verify(m.armFlake("remove"))
    compare(m.armedFlake, "remove:a")
    m.cursor = 2
    verify(m.armFlake("remove"), "another row arms afresh")
    compare(m.armedFlake, "remove:b")
    m.disarm()
    compare(m.armedFlake, "")
    m.armFlake("remove")
    m.armFlake("remove")
    compare(m._writer.command.slice(1), ["flake", "remove", "b"])
  }

  function test_flake_arm_cancel_keys() {
    m.armedFlake = "remove:tool"
    verify(m.keyCancelsFlakeArm(Qt.Key_U))
    verify(!m.keyCancelsFlakeArm(Qt.Key_Space))
    m.armedFlake = "update:tool"
    verify(!m.keyCancelsFlakeArm(Qt.Key_U))
    verify(!m.keyCancelsFlakeArm(Qt.Key_Space))
    verify(m.keyCancelsFlakeArm(Qt.Key_Escape))
  }

  function test_flake_confirm_refused_while_busy_says_why() {
    m.showTab("Flakes")
    m.state = { flakeDir: "/f", flakeFound: true,
                flakes: [{ name: "tool", url: "u" }] }
    m.cursor = 1
    verify(m.armFlake("remove"))
    verify(m.write(["toggle", "app", "x"]))
    compare(m.armFlake("remove"), false)
    compare(m.armedFlake, "")
    compare(m.message, "another change is still running -- try again")
  }

  function test_channel_arm_expires_and_follows_the_selected_row() {
    m.showTab("Selection")
    m.state = { channel: "stable" }
    m.setQuery("git")
    m.runSearch()
    m._searcher.deliver(searchReply("git", "git"))
    m._channelArmTimer.interval = 10
    m.addFromOtherChannel()
    compare(m.armedChannel, "git")
    tryCompare(m, "armedChannel", "")
    m._channelArmTimer.interval = 10000
    m.addFromOtherChannel()
    m.runSearch()
    m._searcher.deliver(searchReply("git", "gitui"))
    compare(m.armedChannel, "")
    verify(!m._writer.running)
  }

  function searchPackages(rows) {
    m.showTab("Selection")
    m.state = { channel: "stable", apps: [{ id: "chrome", label: "Google Chrome" }] }
    m.setQuery("x")
    m.results = rows
    m.userScope = { available: true, reason: "" }
  }
  function flagged(name, flags) { return { kind: "pkg", name: name, scope: "system", flags: flags } }
  function sent() { return m._writer.running ? m._writer.command.slice(1).join(" ") : "" }

  function test_risky_package_takes_two_presses_data() {
    return [
      { tag: "broken", flags: ["broken"], says: ["p is marked broken in nixpkgs", "adds it anyway"] },
      { tag: "insecure", flags: ["insecure"], says: ["p has known security problems", "adds it anyway"] },
      { tag: "both", flags: ["unfree", "broken", "insecure"], says: ["marked broken", "security problems"] }
    ]
  }
  function test_risky_package_takes_two_presses(data) {
    searchPackages([flagged("p", data.flags)])
    m.activate()
    compare(sent(), "")
    data.says.concat("RETURN again").forEach(t => verify(m.message.includes(t), m.message))
    verify(!m.message.includes("CTRL"))
    m.activate()
    compare(sent(), "pkg add --scope system p")
    compare(m.armedAdd, "")
  }
  function test_risky_package_takes_two_presses_for_the_user_too() {
    searchPackages([flagged("p", ["broken"])])
    m.addInUserScope()
    compare(sent(), "")
    verify(m.message.includes("CTRL+RETURN again"), m.message)
    m.addInUserScope()
    compare(sent(), "pkg add --scope user p")
  }
  // nixarchy's writer refuses the bare package of an app, so none is asked for.
  function test_an_apps_package_leads_to_the_app_data() {
    return [{ tag: "return", press: () => m.activate(), key: "RETURN" },
            { tag: "user", press: () => m.addInUserScope(), key: "CTRL+RETURN" },
            { tag: "other channel", press: () => m.addFromOtherChannel(), key: "SHIFT+RETURN" }]
  }
  function test_an_apps_package_leads_to_the_app(data) {
    searchPackages([flagged("google-chrome", ["unfree", "broken", "curated:chrome"])])
    m.state = { channel: "stable", apps: [{ id: "chrome-extra", label: "Chrome extra", category: "A" }, { id: "chrome", label: "Chrome (Browser)", category: "Browser" },
                                          { id: "chrome.settings", settings: true }] }
    data.press()
    compare(m.message, "Chrome is in Apps, with its module and defaults. " + data.key + " again shows it there.")
    compare(m.tabName, "Selection")
    data.press()
    compare(sent(), ""); compare(m.tabName, "Apps"); compare(m.query, "chrome")
    compare(m.rowAt(m.cursor).id, "chrome"); compare(m.armedAdd, ""); compare(m.message, "")
  }
  function test_an_unknown_app_is_named_by_its_id() {
    searchPackages([flagged("p", ["curated:gone"])])
    m.activate()
    verify(m.message.startsWith("gone is in Apps"), m.message)
  }
  function test_ordinary_package_takes_one_press_data() {
    return [{ tag: "none", flags: [] }, { tag: "unfree", flags: ["unfree"] }, { tag: "missing", flags: undefined }]
  }
  function test_ordinary_package_takes_one_press(data) {
    searchPackages([flagged("p", data.flags)])
    m.activate()
    compare(sent(), "pkg add --scope system p")
  }
  function test_a_confirmation_counts_for_one_package_and_one_key() {
    searchPackages([flagged("p", ["broken"]), flagged("q", ["broken"])])
    m.activate(); m.addInUserScope()
    compare(sent(), ""); compare(m.armedAdd, "user:p")
    m.activate()
    compare(sent(), ""); compare(m.armedAdd, "system:p")
    m.addFromOtherChannel()
    compare(sent(), ""); compare(m.armedAdd, ""); compare(m.armedChannel, "p")
    m.activate()
    compare(sent(), ""); compare(m.armedAdd, "system:p"); compare(m.armedChannel, "")
    m.moveCursor(1); m.activate()
    compare(sent(), ""); compare(m.armedAdd, "system:q")
    m.state = { apps: [] }          // no known channel, so nothing to arm there
    m.addFromOtherChannel()
    compare(m.armedAdd, "")
    m.activate()
    compare(sent(), "")
  }
  function test_a_confirmation_ends() {
    searchPackages([flagged("p", ["broken"])])
    compare(m._channelArmTimer.interval, 10000)
    m._channelArmTimer.interval = 10
    m.activate()
    tryCompare(m, "armedAdd", ""); compare(m.message, "")
    m._channelArmTimer.interval = 10000
    m.activate(); m.runSearch()
    m._searcher.deliver(JSON.stringify({ ok: true, query: "x", rows: [flagged("p", ["insecure"])] }))
    compare(m.armedAdd, "", "new results")
    m.activate(); m.message = "something else"
    m.activate()
    compare(sent(), "", "the reason was no longer on screen")
    m.setQuery("xy")
    compare(m.armedAdd, "")
  }
  function test_a_held_key_is_not_a_confirmation() {
    searchPackages([flagged("p", ["broken"])])
    verify(!m.ignoresHeldKey(Qt.Key_Return, true))
    m.activate()
    ;[Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].forEach(k => verify(m.ignoresHeldKey(k, true)))
    verify(!m.ignoresHeldKey(Qt.Key_Return, false)); verify(!m.ignoresHeldKey(Qt.Key_Down, true))
  }
  function test_a_confirmation_waits_for_a_running_change() {
    searchPackages([flagged("p", ["broken"])])
    m.activate()
    verify(m.writeOption(["x", "opt", "set"], "p.q", "system"))
    m.activate()
    compare(sent(), ""); verify(m.message.includes("still running"), m.message)
    m._optWriter.complete('{"ok":true}')
    m.applying = true
    m.activate()
    compare(sent(), ""); verify(m.message.includes("apply is running"), m.message)
    m.applying = false
    m.activate()
    compare(sent(), "pkg add --scope system p")
  }

  function test_addFromOtherChannel_refuses_when_channel_unknown() {
    m.showTab("Selection")
    m.state = { channel: "custom", flakeDir: "/f" }
    m.query = "vlc"
    m.results = [{ name: "vlc" }]
    m.addFromOtherChannel()
    m.addFromOtherChannel()
    compare(m._writer.running, false)
    compare(m.armedChannel, "")
  }

  function test_apply_is_not_offered_during_a_build() {
    var m = PkgModel
    m.applying = true
    var offered = m.armApply("here"), state = m.armingState, said = m.message
    m.applying = false; m.message = ""
    verify(!offered); compare(state, ""); verify(said.indexOf("an apply is running") === 0, said)
  }
}
