import QtQuick
import QtQuick.Window
import QtTest
import Quickshell

TestCase {
  name: "Menu"
  when: windowShown
  width: 800; height: 600
  visible: true

  Component { id: menuC; Menu {} }
  property var menu: null
  property var pkg: null
  property var panel: null
  property var keys: null
  property var search: null
  property var form: null

  function walk(o, test, acc) {
    acc = acc || []
    if (!o) return acc
    if (test(o)) acc.push(o)
    var k = o.children || []
    for (var i = 0; i < k.length; i++) walk(k[i], test, acc)
    return acc
  }
  // The model is the shell's singleton, so the one test leaves behind is the
  // next one's starting state: put back what the cases touch.
  function resetModel() {
    var m = PkgModel
    m.allTabs = true
    if (m._writer.running) m._writer.complete("{}")
    if (m._optWriter.running) m._optWriter.complete("{}")
    m._writer.command = []
    m._apply.running = false; m._applyTerm.running = false
    m._check.running = false; m._reader.running = false
    m._pending.running = false; m._inspector.running = false
    m.busy = false; m.applying = false; m.checkRunning = false
    m.applyLog = []; m.applyOutcome = ""; m.logDetached = false
    m._searchAgain = false; m._searchAbsorbed = true
    m._searcher.running = false; m._searcher.command = []
    m.armingState = ""; m.armedKind = ""; m.armedApply = ""
    m.detailText = ""; m.message = ""; m.inspected = null
    m.pendingDeclare = null; m.checkResult = null
    if (m.naming) m.cancelNaming()
    m.setQuery(""); m.showTab("Apps"); m.cursor = 0
  }
  function openView() {
    if (menu) { panel.contentItem.parent = null; menu.destroy() }
    menu = menuC.createObject(this)
    pkg = null; panel = null
    pkg = PkgModel
    for (var i = 0; i < menu.data.length; i++) {
      var d = menu.data[i]
      if (d && d.contentItem !== undefined) panel = d
    }
    panel.contentItem.parent = this
    panel.contentItem.anchors.fill = this
    keys = walk(panel.contentItem, function (o) { return String(o).indexOf("QQuickFocusScope") === 0 && o.children.length > 3 })[0]
    search = walk(keys, function (o) { return o.placeholderText !== undefined })[0]
    form = walk(keys, function (o) { return o.begin !== undefined && o.finish !== undefined })[0]
    menu.open("{}")
    wait(30)
  }
  // Most cases are about a list, so they start on Apps; the menu opens on Find.
  function fresh() {
    resetModel()
    openView()
    pkg.showTab("Apps"); wait(30)
    pkg._reader.deliver(JSON.stringify({ok:true, apps:[{id:"a",label:"A",kind:"app",enabled:false},{id:"b",label:"B",kind:"app",enabled:false},{id:"c",label:"C",kind:"app",enabled:false}],services:[],packages:[],options:[],drafts:[]}))
  }
  function cleanup() {
    if (menu) { panel.contentItem.parent = null; menu.destroy() }
    menu = null; pkg = null; panel = null; keys = null; search = null; form = null
    resetModel()
    width = 800
  }
  function plainFlick() { return walk(keys, function (o) { return String(o).indexOf("QQuickFlickable") === 0 && o.visible && o.parent === keys })[0] }
  function longText() { var a = []; for (var i = 0; i < 120; i++) a.push("line " + i); return a.join("\n") }
  function flick() { return walk(keys, function (o) { return o.followTail !== undefined })[0] }

  function test_a_open_form_owns_the_keyboard() {
    fresh()
    verify(keys.activeFocus)
    form.begin({ path: "services.x.enable" })
    verify(form.open)
    keyClick(Qt.Key_Down); keyClick(Qt.Key_J); keyClick(Qt.Key_Right); keyClick(Qt.Key_Question)
    keyClick(Qt.Key_A, Qt.ShiftModifier)
    compare(pkg.cursor, 0); compare(pkg.tabName, "Apps"); compare(menu.keysOpen, false); compare(pkg.armingState, "")
    keyClick(Qt.Key_Escape); verify(!form.open)
    wait(30)
    verify(keys.activeFocus && !search.activeFocus, "list has the keyboard again")
  }
  function test_b_key_sheet() {
    fresh()
    menu.keysOpen = true
    keyClick(Qt.Key_Down); compare(menu.keysOpen, true); compare(pkg.cursor, 0)
    keyClick(Qt.Key_X); compare(menu.keysOpen, false); compare(pkg.cursor, 0)
  }
  function test_c_detail() {
    fresh()
    pkg.detailText = "d"
    keyClick(Qt.Key_Shift); compare(pkg.detailText, "d")
    keyClick(Qt.Key_Down); compare(pkg.detailText, "d")
    keyClick(Qt.Key_X); compare(pkg.detailText, ""); compare(pkg.cursor, 0)
  }
  function test_d_log() {
    fresh()
    pkg.applying = true; pkg._apply.running = true; pkg.applyLog = ["l1", "l2"]
    verify(pkg.showingLog)
    var lv = flick(); verify(lv, "log view")
    keyClick(Qt.Key_Down); compare(lv.followTail, false); compare(pkg.cursor, 0)
    keyClick(Qt.Key_End); compare(lv.followTail, true)
    keyClick(Qt.Key_X); compare(pkg.showingLog, true)
    keyClick(Qt.Key_Escape)
    compare(pkg.showingLog, false); compare(pkg.logDetached, true)
    compare(pkg.applying, true); compare(pkg._apply.running, true)
  }
  function test_e_armed() {
    fresh()
    pkg.armingState = "armed"; pkg.armedKind = "here"; pkg.armedApply = "here"
    keyClick(Qt.Key_Shift); compare(pkg.armedApply, "here")
    keyClick(Qt.Key_Down); compare(pkg.armedApply, "")
    pkg.armingState = "armed"; pkg.armedKind = "here"; pkg.armedApply = "here"
    keyClick(Qt.Key_A)
    compare(pkg.applying, true, "A confirmed the armed apply")
  }
  function test_f_naming() {
    fresh()
    pkg.showTab("Flakes"); wait(30)
    verify(search.activeFocus, "flakes puts the keyboard in the field")
    pkg.inspected = { ok: true, ref: "github:o/r", rows: [] }
    search.text = "github:o/r"
    var s = pkg.beginNaming(); verify(pkg.naming)
    search.text = s
    keyClick(Qt.Key_Escape)
    compare(pkg.naming, false); compare(search.text, "github:o/r")
  }
  function test_g_search_field() {
    fresh()
    keyClick(Qt.Key_Slash); verify(search.activeFocus)
    keyClick(Qt.Key_L); compare(search.text, "l"); compare(pkg.tabName, "Apps")
    keyClick(Qt.Key_Tab); compare(pkg.tabName, "Services"); verify(!search.activeFocus); verify(keys.activeFocus)
  }
  function test_h_focus_tabs() {
    fresh()
    pkg.showTab("Flakes"); wait(30); verify(search.activeFocus)
    pkg.showTab("Apps"); wait(30); verify(keys.activeFocus); verify(!search.activeFocus)
  }
  function test_i_escape_ladder() {
    fresh()
    keyClick(Qt.Key_Slash); keyClick(Qt.Key_X); compare(search.text, "x")
    keyClick(Qt.Key_Escape)
    compare(search.text, ""); verify(menu.opened); verify(keys.activeFocus && !search.activeFocus)
    keyClick(Qt.Key_Escape); compare(menu.opened, false)
  }
  function test_j_close_finishes_form() {
    fresh()
    form.begin({ path: "services.x.enable" }); menu.close()
    verify(!form.open); compare(menu.opened, false)
  }

  function test_k_search_hands_back_on_down() {
    fresh()
    keyClick(Qt.Key_Slash); verify(search.activeFocus)
    keyClick(Qt.Key_Down)
    verify(!search.activeFocus); verify(keys.activeFocus); compare(pkg.cursor, 1)
  }
  function test_l_search_return_hands_back() {
    fresh()
    keyClick(Qt.Key_Slash); keyClick(Qt.Key_Return)
    verify(!search.activeFocus); verify(keys.activeFocus)
    compare(pkg._writer.running, true)
  }

  function test_m_key_sheet_scrolls() {
    fresh()
    menu.keyText = longText(); menu.keysOpen = true
    var v = plainFlick(); verify(v, "key sheet view"); verify(v.contentHeight > v.height)
    keyClick(Qt.Key_Down); verify(v.contentY > 0); var y = v.contentY
    keyClick(Qt.Key_Up); verify(v.contentY < y)
    keyClick(Qt.Key_End); compare(v.contentY, v.contentHeight - v.height)
    keyClick(Qt.Key_Home); compare(v.contentY, 0)
    compare(menu.keysOpen, true); compare(pkg.cursor, 0)
  }
  function test_n_detail_scrolls() {
    fresh()
    pkg.detailText = longText()
    var v = plainFlick(); verify(v, "detail view"); verify(v.contentHeight > v.height)
    keyClick(Qt.Key_J); verify(v.contentY > 0)
    keyClick(Qt.Key_PageDown); verify(v.contentY > 0)
    keyClick(Qt.Key_Home); compare(v.contentY, 0)
    compare(pkg.detailText, longText()); compare(pkg.cursor, 0)
  }
  function test_o_armed_cancelled_by_a_non_moving_key() {
    fresh()
    pkg.armingState = "armed"; pkg.armedKind = "here"; pkg.armedApply = "here"
    verify(keys.activeFocus && !search.activeFocus)
    keyClick(Qt.Key_Question)
    compare(pkg.armedApply, ""); compare(pkg.armingState, "")
    menu.keysOpen = false
    pkg.armingState = "reading"
    keyClick(Qt.Key_Slash)
    compare(pkg.armingState, "")
  }
  function test_p_naming_return() {
    fresh()
    pkg.showTab("Flakes"); wait(30)
    pkg.inspected = { ok: true, ref: "github:o/r", rows: [] }
    search.text = "github:o/r"
    search.text = pkg.beginNaming(); search.text = "myname"
    verify(pkg.write(["toggle", "app", "a"]))
    keyClick(Qt.Key_Return)
    compare(pkg.naming, true); compare(search.text, "myname")
    pkg._writer.complete("{}")
    keyClick(Qt.Key_Return)
    compare(pkg.naming, false); compare(search.text, "")
    compare(pkg._writer.command.slice(1).join(" "), "flake add myname github:o/r")
  }
  function test_q_search_forwards_up_and_enter() {
    fresh()
    pkg.cursor = 2
    keyClick(Qt.Key_Slash); verify(search.activeFocus)
    keyClick(Qt.Key_Up); verify(!search.activeFocus); compare(pkg.cursor, 1)
    keyClick(Qt.Key_Slash); verify(search.activeFocus)
    keyClick(Qt.Key_Enter); verify(!search.activeFocus); compare(pkg._writer.running, true)
  }
  function test_r_escape_ladder_in_full() {
    fresh()
    search.text = "x"
    pkg.inspected = { ok: true, ref: "github:o/r", rows: [] }
    pkg.checkRunning = true; pkg._check.running = true
    keyClick(Qt.Key_Escape)
    compare(pkg._check.running, false); verify(pkg.inspected !== null); compare(search.text, "x")
    pkg.checkRunning = false
    keyClick(Qt.Key_Escape)
    compare(pkg.inspected, null); compare(search.text, "x"); verify(menu.opened)
    keyClick(Qt.Key_Escape); compare(search.text, ""); verify(menu.opened)
    keyClick(Qt.Key_Escape); compare(menu.opened, false)
  }
  function test_s_reopens_fresh() {
    fresh()
    menu.close()
    verify(!keys.visible); compare(menu.opened, false)
    search.text = "x"; pkg.setQuery("x")
    menu.keysOpen = true; pkg.detailText = "detail"
    compare(pkg.tabName, "Apps"); compare(pkg.query, "x")
    menu.open("{}"); wait(30)
    compare(pkg.tabName, "Find"); compare(search.text, ""); compare(pkg.query, "")
    compare(menu.keysOpen, false); compare(pkg.detailText, "")
    verify(search.activeFocus)

    menu.close()
    pkg.setQuery("orphan")
    compare(search.text, ""); compare(pkg.query, "orphan")
    menu.open("{}"); wait(30)
    compare(pkg.query, "")

    menu.close()
    pkg.showTab("Services"); compare(pkg.tabName, "Services")
    menu.open("{}"); wait(30)
    compare(pkg.tabName, "Find")
  }
  function test_s2_message_is_per_view_but_a_late_result_survives_unload() {
    fresh()
    pkg.message = "armed text"
    menu.close(); compare(pkg.message, "", "a message belongs to the view that showed it")
    pkg.message = "applied"            // arrives while the menu is unloaded
    menu.open("{}"); wait(30)
    compare(pkg.message, "applied", "the next open shows the late result")
  }
  function test_s3_work_outlives_the_menu() {
    fresh()
    verify(pkg.write(["toggle", "app", "a"]))
    pkg.applying = true; pkg._apply.running = true
    panel.contentItem.parent = null; menu.destroy(); menu = null
    wait(30)
    compare(PkgModel._apply.running, true); compare(PkgModel._writer.running, true)
    compare(PkgModel.applying, true)
  }
  function test_s4_armed_state_is_dropped_on_close_and_a_late_result_survives() {
    fresh()
    pkg.armingState = "armed"; pkg.armedKind = "here"; pkg.armedApply = "here"; pkg.message = "press a again"
    menu.close()
    compare(pkg.armingState, ""); compare(pkg.armedApply, ""); compare(pkg.message, "")
    pkg.message = "applied"
    menu.open("{}"); wait(30)
    compare(pkg.message, "applied", "open's reset does not disarm over a late result")
  }
  function test_s5_unload_without_close_drops_view_state() {
    fresh()
    pkg.armingState = "armed"; pkg.armedKind = "here"; pkg.armedApply = "here"; pkg.message = "press a again"
    panel.contentItem.parent = null; menu.destroy(); menu = null
    wait(30)
    compare(PkgModel.armingState, ""); compare(PkgModel.message, "")
  }
  function test_t_shift_a_starts_terminal_apply() {
    fresh()
    verify(keys.activeFocus && !search.activeFocus)
    keyClick(Qt.Key_A, Qt.ShiftModifier)
    compare(pkg.armingState, "reading"); compare(pkg.armedKind, "terminal")
  }
  function test_u_shift_return_declares_without_follows() {
    fresh()
    pkg.showTab("Flakes"); wait(30)
    pkg.inspected = { ok: true, ref: "path:/tool", nixosModules: [] }
    search.text = "path:/tool"
    search.text = pkg.beginNaming(); search.text = "tool"
    keyClick(Qt.Key_Return, Qt.ShiftModifier)
    compare(pkg._writer.command.slice(1), ["flake", "add", "--no-follows", "tool", "path:/tool"])
  }
  function test_v_u_twice_updates_declared_input() {
    fresh()
    pkg.showTab("Flakes"); wait(30)
    pkg.state = { flakeDir: "/f", flakeFound: true,
                  flakes: [{ name: "tool", url: "path:/tool", locked: true, mine: true, inspectable: true, flake: true }] }
    pkg.cursor = 1
    search.focus = false; keys.forceActiveFocus()
    keyClick(Qt.Key_U)
    keyClick(Qt.Key_U)
    compare(pkg._writer.command.slice(1), ["flake", "update", "tool"])
  }
  function test_w_ctrl_return_adds_user_package_only_in_search() {
    fresh()
    pkg.showTab("Selection")
    pkg.query = "git"; pkg.results = [{kind:"pkg", name:"git", scope:"system"}]
    pkg.userScope = {available:true, reason:""}
    keys.forceActiveFocus()
    keyClick(Qt.Key_Return, Qt.ControlModifier)
    compare(pkg._writer.command.slice(1), ["pkg", "add", "--scope", "user", "git"])
  }
  function riskyRows() {
    fresh()
    pkg.showTab("Selection")
    pkg.query = "x"; pkg.userScope = {available:true, reason:""}
    pkg.results = [{kind:"pkg", name:"p", scope:"system", flags:["broken"]}, {kind:"pkg", name:"q", scope:"system", flags:["broken"]}]
    keys.forceActiveFocus()
    wait(30)
  }
  function test_risky_package_needs_a_second_press_data() {
    return [{ tag: "return", key: Qt.Key_Return, mod: Qt.NoModifier, scope: "system" },
            { tag: "space", key: Qt.Key_Space, mod: Qt.NoModifier, scope: "system" },
            { tag: "ctrl", key: Qt.Key_Return, mod: Qt.ControlModifier, scope: "user" }]
  }
  function test_risky_package_needs_a_second_press(data) {
    riskyRows()
    keyClick(data.key, data.mod)
    verify(!pkg._writer.running); compare(pkg.armedAdd, data.scope + ":p")
    keyClick(data.key, data.mod)
    compare(pkg._writer.command.slice(1), ["pkg", "add", "--scope", data.scope, "p"])
  }
  function test_an_apps_package_opens_the_app() {
    fresh()
    pkg.showTab("Selection"); search.text = "chrome"
    pkg.state = { apps: [{ id: "a", label: "A", enabled: false }, { id: "chrome", label: "Chrome (Browser)", enabled: false }] }
    pkg.results = [{kind:"pkg", name:"google-chrome", scope:"system", flags:["curated:chrome"]}]
    search.forceActiveFocus(); wait(30)
    keyClick(Qt.Key_Return); keyClick(Qt.Key_Return)
    compare(pkg.tabName, "Apps"); compare(search.text, "chrome"); verify(!search.activeFocus)
    compare(sent(), ""); compare(hint(), "Return Turn on")
    keyClick(Qt.Key_Return)
    compare(sent(), "toggle app chrome")
  }
  function test_return_then_space_is_the_same_action() {
    riskyRows()
    keyClick(Qt.Key_Return); keyClick(Qt.Key_Space)
    compare(pkg._writer.command.slice(1), ["pkg", "add", "--scope", "system", "p"])
  }
  function test_risky_package_other_keys_cancel() {
    riskyRows()
    keyClick(Qt.Key_Return)
    compare(pkg.armedAdd, "system:p")
    keyClick(Qt.Key_Question)
    compare(pkg.armedAdd, ""); compare(pkg.message, "")
  }
  function test_risky_package_click_explains_first() {
    riskyRows()
    var row = walk(keys, function (o) { return o.modelData !== undefined && o.modelData.name === "q" && o.current !== undefined })[0]
    verify(row)
    mouseClick(row)
    verify(!pkg._writer.running); compare(pkg.armedAdd, "system:q")
    wait(500)
    mouseClick(row)
    compare(pkg._writer.command.slice(1), ["pkg", "add", "--scope", "system", "q"])
  }
  function hint() { return findChild(keys, "contextHint").text }
  function sent() { return pkg._writer.running ? pkg._writer.command.slice(1).join(" ") : "" }

  // Each key a hint names, pressed for real.
  function test_hinted_keys_do_what_they_say_data() {
    var tool = { flakeDir: "/f", flakeFound: true, flakes: [{ name: "tool", url: "path:/tool", locked: true, mine: true, inspectable: true, flake: true }] }
    return [
      { tag: "app", tab: "Apps", state: { apps: [{ id: "a", enabled: false }] }, says: "Return Turn on", key: Qt.Key_Return, sends: "toggle app a" },
      { tag: "service", tab: "Services", state: { services: [{ id: "s", enabled: true }] }, says: "Return Turn off", key: Qt.Key_Return, sends: "toggle service s" },
      { tag: "selection", tab: "Selection", state: { packages: [{ attr: "git", scope: "system" }] }, says: "Return Remove", key: Qt.Key_Return, sends: "pkg remove --scope system git" },
      { tag: "option", tab: "Options", state: { options: [{ path: "a.b", scope: "system" }] }, says: "Space Remove", key: Qt.Key_Space, sends: "opt remove --scope system a.b" },
      { tag: "draft", tab: "Drafts", state: { drafts: [{ name: "d" }] }, says: "Return Mark as reviewed", key: Qt.Key_Return, sends: "draft undraft d" },
      { tag: "flake remove", tab: "Flakes", cursor: 1, twice: true, state: tool, says: "Space Remove", key: Qt.Key_Space, sends: "flake remove tool" },
      { tag: "flake update", tab: "Flakes", cursor: 1, twice: true, state: tool, says: "U Update", key: Qt.Key_U, sends: "flake update tool" }
    ]
  }
  function test_hinted_keys_do_what_they_say(d) {
    fresh()
    pkg.showTab(d.tab); pkg.state = d.state; pkg.cursor = d.cursor || 0
    keys.forceActiveFocus(); search.focus = false
    wait(30)
    verify(hint().includes(d.says), hint())
    keyClick(d.key)
    if (d.twice) keyClick(d.key)
    compare(sent(), d.sends)
  }
  function test_hinted_edit_inspect_and_channel_keys() {
    fresh()
    pkg.showTab("Options"); pkg.state = { options: [{ path: "a.b", scope: "system" }] }
    keys.forceActiveFocus(); wait(30)
    verify(hint().includes("Return Edit"))
    keyClick(Qt.Key_Return)
    verify(form.open)
    fresh()
    pkg.showTab("Flakes"); search.text = "path:/x"; search.forceActiveFocus(); wait(30)
    compare(hint(), "Return Inspect")
    keyClick(Qt.Key_Return)
    compare(pkg._inspector.command.slice(1), ["flake", "show", "path:/x"])
    fresh()
    pkg.showTab("Selection"); pkg.query = "g"; pkg.state = { channel: "stable" }; pkg.results = [{ name: "git" }]
    keys.forceActiveFocus(); wait(30)
    verify(hint().includes("Shift+Return From unstable"))
    keyClick(Qt.Key_Return, Qt.ShiftModifier); keyClick(Qt.Key_Return, Qt.ShiftModifier)
    compare(sent(), "pkg add --scope system --unstable git")
  }
  function queueRow(row) {
    fresh()
    pkg.showTab("Queue")
    pkg.pendingData = { ok: true, total: 1, files: [], sources: row.path ? { apps: row.path } : {},
                        changes: [{ change: "on", marker: "app:a", file: "apps", line: "a.enable = true;" }] }
    keys.forceActiveFocus(); wait(30)
  }
  function test_hinted_queue_keys() {
    queueRow({ path: "/f/apps.nix" })
    verify(hint().includes("Return Open file"), hint())
    Quickshell.launched = []
    keyClick(Qt.Key_Return)
    compare(Quickshell.launched, [["omarchy-launch-editor", "/f/apps.nix"]])
    queueRow({})
    verify(hint().includes("Return Show details"), hint())
    keyClick(Qt.Key_Return)
    compare(pkg.detailText, "a.enable = true;")
    queueRow({})
    verify(hint().includes("C Check   Shift+C Dry run"), hint())
    keyClick(Qt.Key_C)
    compare(pkg._check.command.slice(1), ["check"])
    verify(!hint().includes("Check"), hint())
    queueRow({})
    keyClick(Qt.Key_C, Qt.ShiftModifier)
    compare(pkg._check.command.slice(1), ["check", "--dry-run"])
  }
  function test_moving_the_caret_cancels_a_confirmation() {
    riskyRows()
    search.text = "x"; pkg.results = [{kind:"pkg", name:"p", scope:"system", flags:["broken"]}]; pkg.state = { channel: "stable" }
    search.forceActiveFocus()
    keyClick(Qt.Key_Return)
    compare(pkg.armedAdd, "system:p")
    search.forceActiveFocus()
    keyClick(Qt.Key_Left)
    compare(pkg.armedAdd, "")
    pkg.addFromOtherChannel(); compare(pkg.armedChannel, "p")
    keyClick(Qt.Key_Right)
    compare(pkg.armedChannel, "")
  }
  function test_stale_index_line_names_working_keys() {
    fresh()
    pkg.showTab("Selection"); search.text = "git"; search.forceActiveFocus()
    pkg.indexStale = true
    try {
      var line = findChild(keys, "scopeStatus")
      verify(line.text.includes("Esc, then R rebuilds it"), line.text)
      keyClick(Qt.Key_Escape); keyClick(Qt.Key_R)
      verify(pkg.reindexing)
    } finally { pkg.indexStale = false; pkg._reindexer.running = false; pkg.reindexing = false }
  }
  // ---- Find (#128) ----------------------------------------------------
  function test_opens_on_find_ready_to_type() {
    resetModel(); openView()
    compare(pkg.tab, 0); compare(pkg.tabName, "Find"); verify(search.activeFocus)
    verify(findChild(keys, "emptyHint").text.startsWith("Type what you want"))
    keyClick(Qt.Key_A); keyClick(Qt.Key_Question); keyClick(Qt.Key_L)
    compare(search.text, "a?l"); compare(pkg.armingState, ""); compare(pkg.tabName, "Find")
    keyClick(Qt.Key_Escape)
    compare(search.text, ""); verify(search.activeFocus, "ready for the next search"); verify(menu.opened)
    keyClick(Qt.Key_Down)
    compare(pkg.tabName, "Find"); verify(!search.activeFocus)
    keyClick(Qt.Key_Question); verify(menu.keysOpen); keyClick(Qt.Key_X)
    keyClick(Qt.Key_A); compare(pkg.armingState, "reading")
    keyClick(Qt.Key_Slash); verify(search.activeFocus)
    keyClick(Qt.Key_Tab); compare(pkg.tabName, "Apps"); verify(!search.activeFocus)
    keyClick(Qt.Key_Backtab); compare(pkg.tabName, "Find"); wait(30); verify(search.activeFocus)
    keyClick(Qt.Key_Backtab); compare(pkg.tabName, "Find"); wait(30); verify(search.activeFocus, "no tab before Find: the field keeps the keyboard")
    keyClick(Qt.Key_Escape); verify(!menu.opened)
  }
  function test_find_stale_index_line_names_working_keys() {
    searched("Find", [pkgRow("foo-b")])
    goTo("foo-b"); search.forceActiveFocus()
    pkg.indexStale = true
    try {
      var line = findChild(keys, "scopeStatus")
      verify(line.text.includes("Down, then R rebuilds it"), line.text)
      keyClick(Qt.Key_Down); keyClick(Qt.Key_R)
      verify(pkg.reindexing)
    } finally { pkg.indexStale = false; pkg._reindexer.running = false; pkg.reindexing = false }
  }
  function test_a_long_flake_note_is_cut_and_f2_shows_it_all() {
    width = 600
    fresh(); pkg.showTab("Flakes"); wait(30)
    pkg.state = { flakeDir: "/etc/nixos", flakeFound: false }
    menu.focusList(); keyClick(Qt.Key_Down); wait(30)
    var item = theList().currentItem, name = findChild(item, "rowName")
    verify(name.truncated)
    verify(name.mapToItem(item, name.width, 0).x <= item.width, "ends inside the row")
    keyClick(Qt.Key_F2)
    compare(pkg.detailText, pkg.rowAt(1).label)
    keyClick(Qt.Key_Escape)
    pkg.state = { flakeDir: "/f", flakeFound: true }
    wait(30)
    verify(!findChild(keys, "detailsAction").visible, "a short line needs no details")
  }
  function foundState() {
    return { ok: true, channel: "stable", services: [{ id: "foosvc", label: "foosvc", enabled: true }],
             apps: [{ id: "foo", label: "Foo (Browser)", enabled: false }, { id: "chrome", label: "Chrome (Browser)", enabled: false }],
             packages: [], options: [], drafts: [] }
  }
  function answer(rows) { return JSON.stringify({ ok: true, query: "foo", rows: rows }) }
  function pkgRow(name, flags) { return { kind: "pkg", name: name, scope: "system", flags: flags || [] } }
  function optRow(name, scope) { return { kind: "opt", name: name, scope: scope || "system", type: "boolean", flags: [] } }
  // The tab with "foo" typed, its rows there, and the list holding the keyboard.
  function searched(tab, rows, state) {
    fresh()
    pkg.showTab(tab); pkg.state = state || foundState(); pkg.userScope = { available: true, reason: "" }
    search.text = "foo"
    if (pkg.indexTab) { pkg.runSearch(); pkg._searcher.deliver(answer(rows)) }
    menu.focusList(); wait(30)
  }
  function goTo(id) { pkg.cursor = pkg.rows().map(r => r.id || r.name).lastIndexOf(id); verify(pkg.rowAt(pkg.cursor), id) }
  function outcome(tab) {
    return sent() || (form.open ? "form " + form.path + " " + form.scope : "")
      || (pkg.tabName !== tab ? pkg.tabName + " " + search.text : "")
      || (pkg.armedAdd || pkg.armedChannel ? "asks" : "nothing")
  }
  // What each key does on each kind of row: first press, then second.
  function test_find_keys_do_what_the_rows_own_tab_does_data() {
    var none = Qt.NoModifier, ctrl = Qt.ControlModifier, shift = Qt.ShiftModifier, ret = Qt.Key_Return
    var rows = {
      app: ["Apps", { id: "foo" }, "toggle app foo", "toggle app foo", "toggle app foo", "nothing"],
      service: ["Services", { id: "foosvc" }, "toggle service foosvc", "toggle service foosvc", "toggle service foosvc", "nothing"],
      option: ["Options", optRow("programs.foo.enable"), "form programs.foo.enable system", "nothing", "form programs.foo.enable system", "nothing"],
      userOption: ["Options", optRow("programs.foo.enable", "user"), "form programs.foo.enable user", "nothing", "form programs.foo.enable user", "nothing"],
      package: ["Selection", pkgRow("foo"), "pkg add --scope system foo", "pkg add --scope system foo", "pkg add --scope user foo", "asks > pkg add --scope system --unstable foo"],
      broken: ["Selection", pkgRow("foo", ["broken"]), "asks > pkg add --scope system foo", "asks > pkg add --scope system foo", "asks > pkg add --scope user foo", "asks > pkg add --scope system --unstable foo"],
      appPackage: ["Selection", pkgRow("google-chrome", ["curated:chrome"]), "asks > Apps chrome", "asks > Apps chrome", "asks > Apps chrome", "asks > Apps chrome"]
    }
    var out = []
    for (var k in rows) {
      var r = rows[k];
      [["return", ret, none, r[2]], ["space", Qt.Key_Space, none, r[3]], ["ctrl", ret, ctrl, r[4]], ["shift", ret, shift, r[5]]].forEach(c =>
        out.push({ tag: k + " " + c[0], tab: r[0], row: r[1], key: c[1], mod: c[2], does: c[3].split(" > ") }))
    }
    return out
  }
  function test_find_keys_do_what_the_rows_own_tab_does(d) {
    [d.tab, "Find"].forEach(tab => {
      searched(tab, d.row.id ? [] : [d.row])
      goTo(d.row.id || d.row.name)
      keyClick(d.key, d.mod)
      compare(outcome(tab), d.does[0], tab + ", first press")
      if (d.does.length > 1) {
        keys.handleKey({ key: d.key, modifiers: d.mod, isAutoRepeat: true })
        compare(outcome(tab), d.does[0], tab + ", held")
        keyClick(d.key, d.mod)
        compare(outcome(tab), d.does[1], tab + ", second press")
      }
    })
  }
  function test_find_user_scope_unavailable_says_why() {
    searched("Find", [pkgRow("foo-tool")])
    pkg.userScope = { available: false, reason: "no Home Manager" }
    goTo("foo-tool")
    keyClick(Qt.Key_Return, Qt.ControlModifier)
    compare(sent(), ""); compare(pkg.message, "no Home Manager")
  }
  function theList() { return walk(keys, function (o) { return String(o).indexOf("QQuickListView") === 0 })[0] }
  function onRow(name) {
    compare(pkg.rowAt(pkg.cursor).name, name)
    compare(theList().currentIndex, pkg.cursor)
    verify(theList().currentItem.modelData.name === name)
  }
  function test_find_keeps_the_selected_row_when_rows_arrive() {
    searched("Find", [pkgRow("foo-b")])
    goTo("foo-b")
    pkg.runSearch(); pkg._searcher.deliver(answer([optRow("programs.foo.enable"), pkgRow("foo-a"), pkgRow("foo-b")]))
    onRow("foo-b")
    var more = foundState(); more.apps.unshift({ id: "food", label: "Food", enabled: false })
    pkg.refresh(); pkg._reader.deliver(JSON.stringify(more))
    onRow("foo-b")
    keyClick(Qt.Key_Return)
    compare(sent(), "pkg add --scope system foo-b")
  }
  function test_find_same_name_in_two_groups_is_two_rows() {
    searched("Find", [optRow("foo", "user"), pkgRow("foo")])
    pkg.cursor = pkg.count - 1
    pkg.runSearch(); pkg._searcher.deliver(answer([optRow("foo"), optRow("foo", "user"), pkgRow("foo")]))
    compare(pkg.rowAt(pkg.cursor).kind, "pkg")
    pkg.cursor--
    pkg.runSearch(); pkg._searcher.deliver(answer([optRow("foo", "user"), optRow("foo"), pkgRow("foo")]))
    compare(pkg.rowAt(pkg.cursor).scope, "user")
  }
  function test_find_a_lost_row_leaves_nothing_to_act_on() {
    var state = foundState(); state.services = []
    searched("Find", [pkgRow("foo-b", ["broken"])], state)
    goTo("foo-b")
    keyClick(Qt.Key_Return); compare(pkg.armedAdd, "system:foo-b")
    pkg.runSearch(); pkg._searcher.deliver(answer([]))
    compare(pkg.armedAdd, ""); compare(pkg.message, ""); compare(pkg.count, 1)
    keyClick(Qt.Key_Return); keyClick(Qt.Key_Space); keyClick(Qt.Key_Return, Qt.ControlModifier); keyClick(Qt.Key_Return, Qt.ShiftModifier)
    compare(outcome("Find"), "nothing"); compare(hint(), "")
    compare(theList().currentIndex, -1)
    keyClick(Qt.Key_Backtab); keyClick(Qt.Key_Return)
    compare(outcome("Find"), "nothing", "Shift+Tab has no tab to go to, so it selects nothing"); compare(pkg.cursor, -1)
    menu.focusList()
    pkg.refresh(); pkg._reader.deliver(JSON.stringify(state))
    keyClick(Qt.Key_Return); compare(outcome("Find"), "nothing", "a later answer selects nothing either")
    keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
    compare(sent(), "toggle app foo")
  }
  function test_find_a_failed_search_leaves_nothing_to_act_on() {
    searched("Find", [pkgRow("foo-b")])
    goTo("foo-b")
    pkg.runSearch(); pkg._searcher.deliver(JSON.stringify({ ok: false, error: "Index unavailable" }))
    keyClick(Qt.Key_Return); compare(outcome("Find"), "nothing")
  }
  // An answer from before a write or a refresh says what is no longer true.
  function test_find_drops_an_answer_from_before_data() {
    return [{ tag: "an option write", ask: () => {
              verify(pkg.writeOption(["x", "opt", "set"], "p.q", "system"))
              pkg._optWriter.complete('{"ok":true}')
            } },
            { tag: "an options refresh", ask: () => { pkg.refreshOptions(); pkg._optionsRefresh.deliver(JSON.stringify({ ok: true, source: "flake" })) } },
            { tag: "a finished write", ask: () => {
              verify(pkg.write(["toggle", "app", "a"]))
              pkg._writer.complete(JSON.stringify(foundState()))
            } },
            { tag: "an index rebuild", ask: () => pkg._reindexer.deliver(JSON.stringify({ ok: true, indexStale: false })) },
            { tag: "leaving and coming back", ask: () => { pkg.showTab("Options"); pkg.showTab("Find"); search.text = "foo"; pkg.runSearch() }, empties: true }]
  }
  function test_find_drops_an_answer_from_before(d) {
    searched("Find", [pkgRow("foo-now")])
    goTo("foo-now")
    pkg.runSearch()
    d.ask()
    pkg._searcher.deliver(answer([pkgRow("foo-old")]))
    verify(!pkg.results.some(r => r.name === "foo-old"), "the old answer is dropped")
    if (!d.empties) onRow("foo-now")
    verify(pkg._searcher.running, "and the question is asked again")
    pkg._searcher.deliver(answer([pkgRow("foo-new"), pkgRow("foo-now")]))
    compare(pkg.results.length, 2)
    if (!d.empties) onRow("foo-now")
  }

  function test_x_ctrl_return_acts_as_return_elsewhere() {
    fresh()
    keyClick(Qt.Key_Return, Qt.ControlModifier)
    compare(pkg._writer.running, true)
    compare(pkg._writer.command.slice(1), ["toggle", "app", "a"])
  }
  function test_search_does_not_queue_a_previous_result() {
    fresh()
    pkg.showTab("Selection")
    search.text = "git"
    pkg.runSearch()
    pkg._searcher.deliver(JSON.stringify({ok:true,query:"git",rows:[{name:"git"}]}))
    search.text = "ripgrep"
    search.forceActiveFocus()
    keyClick(Qt.Key_Return)
    keyClick(Qt.Key_Return, Qt.ControlModifier)
    keyClick(Qt.Key_Return, Qt.ShiftModifier)
    verify(!pkg._writer.running)
    var hint = findChild(keys, "emptyHint")
    verify(hint.text.startsWith("Searching"))
    pkg.runSearch()
    pkg._searcher.deliver(JSON.stringify({ok:false,error:"Index unavailable"}))
    compare(hint.text, "Index unavailable")
    pkg.runSearch()
    pkg._searcher.deliver(JSON.stringify({ok:true,query:"ripgrep",rows:[]}))
    verify(hint.text.startsWith("nothing matches"))
  }

  function test_channel_confirmation_rejects_repeat_and_unrelated_keys() {
    fresh()
    pkg.showTab("Selection")
    pkg.state = { channel: "stable" }
    search.text = "git"
    pkg.results = [{ name: "git" }, { name: "gitui" }]
    keyClick(Qt.Key_Return, Qt.ShiftModifier)
    compare(pkg.armedChannel, "git")
    keys.handleKey({key: Qt.Key_Return, modifiers: Qt.ShiftModifier, isAutoRepeat: true})
    compare(pkg.armedChannel, "git")
    verify(!pkg._writer.running)
    keyClick(Qt.Key_X)
    compare(pkg.armedChannel, "")
    keyClick(Qt.Key_Return, Qt.ShiftModifier)
    verify(!pkg._writer.running)
    var list = walk(keys, function(o) { return String(o).indexOf("QQuickListView") === 0 })[0]
    var other = list.itemAtIndex(1)
    verify(other !== null)
    mouseClick(other, 10, 10)
    compare(pkg.armedChannel, "")
    compare(pkg._writer.command.slice(-1)[0], "gitui")
    verify(!pkg._writer.command.includes("--unstable"))
  }

  function test_build_log_can_be_reopened_by_key_and_pointer() {
    fresh()
    pkg.apply()
    verify(pkg.showingLog)
    keyClick(Qt.Key_Escape)
    menu.close()
    panel.contentItem.parent = null
    menu.destroy()
    menu = null
    wait(0)
    openView()
    var action = findChild(keys, "viewLogAction")
    verify(action.visible)
    verify(action.text.startsWith("Build running"))
    keyClick(Qt.Key_Slash)
    keyClick(Qt.Key_F3)
    verify(pkg.showingLog)
    verify(!search.activeFocus)
    keyClick(Qt.Key_Escape)
    pkg._apply.stdout.feed('{"nixarchyPkgApply":{"ok":false,"message":"build error"}}')
    verify(action.text.startsWith("Last in-panel build failed"))
    mouseClick(action)
    verify(pkg.showingLog)
    verify(pkg.applyLog.slice(-1)[0].includes("build error"))
    verify(keys.activeFocus)
  }

  function test_f4_shows_and_hides_tabs() {
    fresh()
    pkg.allTabs = false
    pkg.showTab("Queue")
    keyClick(Qt.Key_Slash)
    verify(search.activeFocus)
    search.text = "ab"
    keyClick(Qt.Key_F4)
    verify(pkg.allTabs)
    compare(search.text, "ab"); verify(search.activeFocus); compare(pkg.tabName, "Queue")
    keyClick(Qt.Key_F4)
    verify(!pkg.allTabs)
    compare(search.text, "ab"); verify(search.activeFocus)
    search.text = ""
    pkg.showTab("Selection")
    keyClick(Qt.Key_L); compare(pkg.tabName, "Queue")
    keyClick(Qt.Key_H); compare(pkg.tabName, "Selection")
    keyClick(Qt.Key_Right); compare(pkg.tabName, "Queue")
    keyClick(Qt.Key_Left); compare(pkg.tabName, "Selection")
    keyClick(Qt.Key_Tab); compare(pkg.tabName, "Queue")
    keyClick(Qt.Key_Backtab); compare(pkg.tabName, "Selection")
  }

  function test_the_more_label_fits_a_narrow_menu() {
    width = 720
    fresh()
    pkg.allTabs = false
    pkg.state = {apps: [], packages: Array.from({ length: 100 }, (_, i) => ({ attr: "pkg" + i }))}
    pkg.queued = 120
    wait(0)
    const header = findChild(keys, "header")
    verify(header.contentWidth <= header.width, header.contentWidth + " in " + header.width)
  }

  function test_f4_held_counts_once() {
    fresh()
    pkg.allTabs = false
    const event = repeat => ({ key: Qt.Key_F4, modifiers: Qt.NoModifier, isAutoRepeat: repeat, accepted: false })
    keys.handleKey(event(false)); keys.handleKey(event(true)); keys.handleKey(event(true))
    verify(pkg.allTabs)
  }

  function test_f4_does_nothing_over_the_list_data() {
    return [{ tag: "details", on: () => { pkg.detailText = "x" } },
            { tag: "build log", on: () => { pkg.applying = true; pkg.logDetached = false } },
            { tag: "key sheet", on: () => { menu.keysOpen = true } },
            { tag: "option form", on: () => { form.open = true } }]
  }
  function test_f4_does_nothing_over_the_list(row) {
    fresh()
    pkg.allTabs = false
    row.on()
    try {
      keys.handleKey({ key: Qt.Key_F4, modifiers: Qt.NoModifier, isAutoRepeat: false, accepted: false })
      compare(pkg.allTabs, false)
      verify(pkg.detailText !== "" || pkg.showingLog || menu.keysOpen || form.open, "and the view stays open")
    } finally { pkg.detailText = ""; pkg.applying = false; menu.keysOpen = false; form.open = false }
  }

  function test_narrow_menu_tabs_and_keyboard_details() {
    width = 720
    fresh()
    pkg.state = {apps: [{id:"a",label:"A",note:longText()}], packages: Array.from({ length: 100 }, (_, i) => ({ attr: "pkg" + i }))}
    pkg.queued = 120
    var header = findChild(keys, "header")
    for (var i = 0; i < 6; i++) keyClick(Qt.Key_Tab)   // from Apps
    compare(pkg.tabName, "Queue")
    wait(0)
    verify(header.contentX + header.width >= header.contentWidth - 1)
    verify(keys.activeFocus)
    pkg.showTab("Apps")
    var preview = findChild(keys, "preview")
    verify(!preview.visible)
    keyClick(Qt.Key_F2)
    var detail = plainFlick()
    verify(detail && detail.contentHeight > detail.height)
    keyClick(Qt.Key_PageDown)
    verify(detail.contentY > 0)
    keyClick(Qt.Key_Escape)
    var action = findChild(keys, "detailsAction")
    verify(waitForPolish(action.Window.window))
    mouseClick(action)
    verify(pkg.detailText.includes("line 119"))
    verify(keys.activeFocus)
  }


  // Left and Right belong to the caret while the field has the keyboard (#117).
  function test_arrows_in_the_field_never_change_tab_data() {
    return [ { tag: "right at the end", key: Qt.Key_Right, from: 10, to: 10 },
             { tag: "left at the start", key: Qt.Key_Left, from: 0, to: 0 },
             { tag: "left inside", key: Qt.Key_Left, from: 5, to: 4 } ]
  }
  function test_arrows_in_the_field_never_change_tab(data) {
    fresh(); pkg.showTab("Flakes"); wait(10)
    search.forceActiveFocus(); search.text = "github:a/b"; search.cursorPosition = data.from
    keyClick(data.key)
    compare(pkg.tabName, "Flakes"); compare(search.text, "github:a/b"); compare(search.cursorPosition, data.to)
  }
  function test_arrows_on_the_list_still_change_tab() {
    fresh(); keyClick(Qt.Key_Right); compare(pkg.tabName, "Services"); keyClick(Qt.Key_Left); compare(pkg.tabName, "Apps")
  }
  function test_escape_from_an_inspected_row_goes_to_the_field() {
    fresh(); pkg.showTab("Flakes"); wait(10)
    search.text = ""; menu.focusList(); pkg.inspected = { ok: true, ref: "github:a/b" }
    verify(!search.activeFocus)
    keyClick(Qt.Key_Escape)
    compare(pkg.inspected, null); verify(search.activeFocus)
  }
  function test_escape_on_flakes_stops_a_check_and_keeps_the_field() {
    fresh(); pkg.showTab("Flakes"); wait(10)
    search.forceActiveFocus(); search.text = "github:a/b"
    pkg.checkRunning = true; pkg._check.running = true
    keyClick(Qt.Key_Escape)
    var stopped = !pkg._check.running
    pkg.checkRunning = false
    verify(stopped); compare(search.text, "github:a/b"); verify(search.activeFocus)
  }
  function test_escape_on_flakes_keeps_the_field() {
    fresh(); pkg.showTab("Flakes"); wait(10)
    search.forceActiveFocus(); search.text = "github:a/b"
    pkg.inspected = { ok: true, ref: "github:a/b" }
    keyClick(Qt.Key_Escape)
    compare(pkg.inspected, null); compare(search.text, "github:a/b"); verify(search.activeFocus)
    keyClick(Qt.Key_Escape)
    compare(search.text, ""); verify(search.activeFocus); verify(menu.opened)
  }
}
