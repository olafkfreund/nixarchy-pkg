// Card's layout, measured rather than looked at.
//
// The Window is NOT optional and must not be removed. Item.visible is
// EFFECTIVE visibility, so every item under a bare TestCase reads false --
// and Row lays out by effective visibility, skipping the flags wrapper
// while Card's own `flags.visible ? 3 : 2` reads its binding as true. That
// disagreement is a phantom 10px overflow at every flag count, which cost
// most of a session to chase and was very nearly filed as a defect in the
// #45 fix it was actually exonerating (#51).
import QtQuick
import QtQuick.Window
import QtTest
import qs.Commons
import qs.Commons as Commons

TestCase {
  name: "CardGeometry"
  when: windowShown

  property var theRows: [
    { id: "two",  section: "Alpha", label: "steam", summary: "Digital distribution platform",
      flags: ["unfree", "curated:steam"],
      preview: "steam  1.0\nctrl-t tries it now\nversion:  1.0" },
    { id: "one",  section: "Beta", label: "one (Terminal)", category: "Terminal",
      summary: "one flag here", flags: ["unfree"], note: "a note" },
    { id: "none", section: "Beta", label: "Gamescope", category: "Game", summary: "no flags here", flags: [] }
  ]
  property var appRows: []
  property var selRows: [
    { attr: "ripgrep", channel: "default", summary: "Utility that combines usability",
      version: "15.2.0", flags: [] },
    { attr: "vlc", channel: "other" },
    { attr: "steam", channel: "default",
      summary: "A very long summary that needs to elide before it reaches the tags at a normal card width",
      version: "1.0", flags: ["unfree", "broken", "curated:steam"] },
    { attr: "nosuchpkg", channel: "default" },
    { attr: "searchrow", flags: ["unfree"], summary: "no channel on a search row" },
    { attr: "version-only", channel: "default", version: "2.0", flags: [] },
    { attr: "openssl_1_1", channel: "default", summary: "an insecure package",
      version: "1.1.1w", flags: ["unfree", "insecure"] },
    { attr: "insecure-search", flags: ["insecure"],
      summary: "a search row, no channel" }
  ]
  property var versionedSearch: [
    { kind: "pkg", name: "ripgrep", summary: "Utility that combines usability", type: "",
      flags: ["unfree"], scope: "system", version: "15.2.0",
      preview: "ripgrep  15.2.0\nctrl-t tries it now\nversion:  15.2.0" }
  ]
  // A QtObject, so a test can set tab and cursor and Card sees it change.
  QtObject {
    id: fakeModel
    property var tabs: ["Find", "Apps", "Services", "Selection", "Options", "Drafts", "Flakes", "Queue"]
    property string tabName: "Apps"
    property int tab: tabs.indexOf(tabName)
    property bool allTabs: true
    function tabShown(i) { return allTabs || !["Options", "Drafts", "Flakes"].includes(tabs[i]) }
    function setAllTabs(on) { allTabs = on }
    property int cursor: 0
    property int count: 3
    function rows() { return theRows }
    function viewOf(row) { return row && row.view || tabName }
    function rowAt(i) { return (i >= 0 && i < theRows.length) ? theRows[i] : null }
    property bool busy: false
    property bool reindexing: false
    property string selCount: "2"
    property string queueCount: "?"
    function tabCount(i) { return tabs[i] === "Selection" ? selCount : tabs[i] === "Queue" ? queueCount : "" }
    property bool inspecting: false
    property bool flakeTab: tabName === "Flakes"
    property string query: ""
    property bool searching: query.trim().length > 0
    property bool searchLoading: false
    property string searchError: ""
    property string searchProblem: searchError
    property string indexNote: ""
    property bool messageUrgent: false
    property var homeIssue: null
    property string buildStatus: ""
    property bool checkRunning: false
    property string message: ""
    property int queued: 0
    property string queueError: ""
    property bool queueTab: false
    property bool indexStale: false
    property string optionsStatus: ""
    property bool optionsError: false
    property var userScope: ({ available: false, reason: "Home Manager part is missing" })
    function indexLine(now, typing) { return "index built 14 days ago \u2014 " + (typing ? "\u2193 then " : "") + "r to rebuild \u2014 nixpkgs and 4 more changed" }
    property bool neverApplied: false
    property var state: ({})
    property var inspected: null
    property bool naming: false
    property var index: null
    property bool showingLog: false
    property string applyLog: ""
    property bool applying: false
  }

  function test_user_badge_and_disabled_reason() {
    compare(card.tagsOf({ attr: "git", scope: "user", flags: [] }), ["user"])
    fakeModel.tabName = "Selection"
    theRows = [{ attr: "git", scope: "user" }]
    compare(card.previewText, "Home Manager part is missing")
  }

  // The shell's singleton, the same object the real menu hands its Card.
  property var realModel: PkgModel

  Window {
    id: win
    width: 800; height: 400
    visible: true
    Card { id: card; anchors.fill: parent; model: fakeModel }
    // The real model, for #75: the fake's rows binding hid the trigger.
    // Hidden, so it never takes the pointer from the hover tests.
    Card { id: realCard; width: 800; height: 400; model: realModel; visible: false }
  }
  Component { id: busyCardComponent; Card {} }

  function find(item, cls) {
    if (!item) return null
    if (item.toString().indexOf(cls) === 0) return item
    for (var i = 0; i < item.children.length; i++) {
      var r = find(item.children[i], cls); if (r) return r
    }
    return null
  }
  function byName(item, name) {
    if (!item) return null
    if (item.objectName === name) return item
    for (var i = 0; i < item.children.length; i++) {
      var r = byName(item.children[i], name); if (r) return r
    }
    return null
  }
  function textOf(item) {
    var ts = elidables(item, [])
    return ts.length ? ts[0].text : ""
  }
  function elidables(item, out) {
    if (!item) return out
    if (item.hasOwnProperty("elide") && item.hasOwnProperty("text")) out.push(item)
    for (var i = 0; i < item.children.length; i++) elidables(item.children[i], out)
    return out
  }

  function initTestCase() { appRows = theRows.slice() }

  function init() {
    theRows = appRows
    fakeModel.count = 3
    fakeModel.tabName = "Apps"
    fakeModel.cursor = 0
    fakeModel.busy = false
    fakeModel.reindexing = false
    fakeModel.inspecting = false
    fakeModel.checkRunning = false
    fakeModel.query = ""; fakeModel.state = {}; fakeModel.inspected = null
    fakeModel.naming = false; fakeModel.indexStale = false; fakeModel.index = null; fakeModel.indexNote = ""
    fakeModel.queueTab = false; card.typing = false; fakeModel.applying = false
    fakeModel.userScope = { available: false, reason: "Home Manager part is missing" }
    win.width = 800
    Style.reduceMotion = true
    fakeModel.selCount = "2"
    fakeModel.queueCount = "?"
    // Park the pointer off every row and tab so hover does not leak between tests.
    mouseMove(win.contentItem, win.width - 2, win.height - 2)
  }

  function test_option_rows_show_state_type_and_current_line() {
    var original = theRows
    try {
      theRows = [
        { kind: "opt", name: "x.y", summary: "Set option", type: "boolean",
          set: true, current: "true" },
        { kind: "opt", name: "x.z", summary: "Scaffold option", type: "string",
          set: false, current: "x.z = ;" }
      ]
      fakeModel.tabName = "Options"
      fakeModel.count = 2
      var lv = find(card, "QQuickListView")
      tryCompare(lv, "count", 2)
      for (var i = 0; i < 2; i++) {
        var d = lv.itemAtIndex(i)
        verify(d !== null)
        var row = find(d, "QQuickRow")
        compare(row.children[0].text, i === 0 ? "\u25a0" : "\u25a1")
        var summary = elidables(d, []).pop().text
        verify(summary.indexOf(theRows[i].summary + "  \u00b7  " + theRows[i].type) >= 0)
        if (i === 0) compare(summary.indexOf("  =  true") >= 0, true)
        else compare(summary.indexOf("=") < 0, true, "a scaffold row shows no =")
      }
    } finally {
      theRows = original
      fakeModel.count = 3
    }
  }

  // Every row is checked at both layouts: with the icon column and without.
  function checkSummaries() {
    var lv = find(card, "QQuickListView")
    verify(lv !== null, "the card must have a list")
    tryCompare(lv, "count", 3)
    wait(150)
    for (var n = 0; n < 3; n++) {
      var d = lv.itemAtIndex(n)
      verify(d !== null, "delegate " + n + " must be realised")
      var row = find(d, "QQuickRow")
      var ts = elidables(d, [])
      var summary = ts[ts.length - 1]
      var overflow = summary.x + summary.width - row.width
      verify(overflow <= 0.5,
             "tab " + fakeModel.tab + ", row " + n + ": the summary must fit"
             + " its row -- overflows by " + overflow.toFixed(1))
    }
  }

  function useRows(rows, tab) {
    theRows = rows
    fakeModel.count = rows.length
    fakeModel.tabName = tab
    tryCompare(find(card, "QQuickListView"), "count", rows.length)
  }

  function tagsIn(delegate) {
    var tags = []
    function walk(it) {
      if (!it) return
      if (it.hasOwnProperty("text") && it.parent && it.parent.hasOwnProperty("tone"))
        tags.push({ text: it.text, color: it.parent.tone })
      for (var i = 0; i < it.children.length; i++) walk(it.children[i])
    }
    walk(delegate)
    return tags
  }

  // The property, not the formula. Reproducing the width expression would
  // only assert this file's copy of it (#51).
  function test_summary_fits_its_row_at_every_flag_count() {
    var lv = find(card, "QQuickListView")
    verify(lv !== null, "the card must have a list")
    tryCompare(lv, "count", 3)
    wait(150)

    for (var n = 0; n < 3; n++) {
      var d = lv.itemAtIndex(n)
      verify(d !== null, "delegate " + n + " must be realised")
      var row = find(d, "QQuickRow")
      var ts = elidables(d, [])
      var summary = ts[ts.length - 1]
      var overflow = summary.x + summary.width - row.width
      verify(overflow <= 0.5,
             theRows[n].flags.length + " flag(s): the summary must fit its row"
             + " -- overflows by " + overflow.toFixed(1))
      verify(summary.width >= 0,
             theRows[n].flags.length + " flag(s): width must never be negative")
    }
  }

  // Header Texts in the list's contentItem whose text is a section name.
  function headers(lv) {
    var n = 0, kids = lv.contentItem.children
    for (var i = 0; i < kids.length; i++)
      if (kids[i].visible && (kids[i].text === "Alpha" || kids[i].text === "Beta")) n++
    return n
  }

  function test_sections_on_catalogue_tabs_only() {
    var lv = find(card, "QQuickListView")
    fakeModel.tabName = "Apps"
    tryCompare(lv, "count", 3)
    wait(50)
    compare(headers(lv), 2, "Alpha and Beta, once each")
    // The real model hands the list a new array on every tab change; the
    // fake's rows() reads theRows, so reassign it to match.
    fakeModel.tabName = "Selection"; theRows = theRows.slice()
    wait(50)
    compare(headers(lv), 0, "no headers on the Selection tab")
    fakeModel.tabName = "Apps"; theRows = theRows.slice()
    wait(50)
    compare(headers(lv), 2, "and they come back")
  }

  function footerText() {
    var out = []
    function walk(it) {
      if (!it) return
      if (it.hasOwnProperty("text") && /queue|queued|working/.test(String(it.text))) out.push(String(it.text))
      for (var i = 0; i < it.children.length; i++) walk(it.children[i])
    }
    walk(card)
    return out.join("|")
  }

  // #60: unknown is not zero.
  function test_footer_says_when_the_queue_is_unknown() {
    fakeModel.queued = -1; fakeModel.queueError = "boom"
    card.model = null; card.model = fakeModel
    verify(footerText().indexOf("queue unknown -- boom") >= 0, footerText())
    fakeModel.queueError = ""
    card.model = null; card.model = fakeModel
    verify(footerText().indexOf("reading queue") >= 0, footerText())
    verify(footerText().indexOf("nothing queued") < 0, footerText())
    fakeModel.queued = 0
    card.model = null; card.model = fakeModel
    verify(footerText().indexOf("nothing queued") >= 0, footerText())
  }

  function test_index_line_fits_between_neighbours() {
    fakeModel.indexStale = true
    fakeModel.queued = 12
    fakeModel.neverApplied = true
    fakeModel.busy = false
    card.model = null; card.model = fakeModel
    try {
      for (var width of [800, 480]) {
        win.width = width
        wait(0)
        var texts = elidables(card, [])
        var queue = null, index = null, keys = null
        for (var i = 0; i < texts.length; i++) {
          if (texts[i].text.indexOf("12 changes queued") === 0) queue = texts[i]
          if (texts[i].text.indexOf("index built 14 days ago") === 0) index = texts[i]
          if (texts[i].text === "? keys   a apply   esc close") keys = texts[i]
        }
        verify(queue !== null && index !== null && keys !== null, "footer texts at " + width + " px")
        compare(queue.parent, index.parent)
        compare(index.parent, keys.parent)
        verify(queue.x + queue.width <= index.x, "queue and index overlap at " + width + " px")
        verify(index.x + index.width <= keys.x, "index and keys overlap at " + width + " px")
      }
    } finally {
      fakeModel.indexStale = false
      fakeModel.queued = 0
      fakeModel.neverApplied = false
      win.width = 800
    }
  }

  function test_the_strip_shows_five_tabs_or_all() {
    const names = ["Options", "Drafts", "Flakes"], more = byName(card, "moreTabs")
    const drawn = () => elidables(byName(card, "header"), []).filter(t => t.visible).map(t => t.text)
    try {
      fakeModel.allTabs = false
      verify(names.every(n => !drawn().includes(n)), drawn().join())
      verify(drawn().some(t => t.startsWith("Selection")) && drawn().includes("More F4"), drawn().join())
      wait(0)
      mouseClick(more)
      verify(fakeModel.allTabs)
      verify(names.every(n => drawn().includes(n)), drawn().join())
      verify(drawn().includes("Less F4"))
    } finally { fakeModel.allTabs = true }
  }

  function test_dim_is_fg_at_lower_alpha() {
    compare(card.dim.r, card.fg.r)
    compare(card.dim.g, card.fg.g)
    compare(card.dim.b, card.fg.b)
    verify(card.dim.a < 1, "dim must be translucent, not darker")
  }

  function test_summary_fits_with_and_without_icons() {
    var lv = find(card, "QQuickListView")
    fakeModel.tabName = "Apps"
    checkSummaries()
    var img = find(lv.itemAtIndex(0), "QQuickImage")
    verify(img.visible, "tab 0 must reserve the icon column")
    verify(img.source.toString() !== "", "a found icon is drawn")
    // A missing icon must not be requested at all: image://icon/ answers
    // with a checkerboard that reports itself Ready.
    compare(find(lv.itemAtIndex(1), "QQuickImage").source.toString(), "")
    fakeModel.tabName = "Selection"
    checkSummaries()
    verify(!find(lv.itemAtIndex(0), "QQuickImage").visible,
           "tab 2 must not reserve the icon column")
  }

  // Apps and Services rows carry no preview; the pane composes one, with
  // a blank line between groups and none for a missing field.
  function test_preview_composed_for_app_rows() {
    var pane = byName(card, "preview")
    fakeModel.cursor = 1
    tryCompare(pane, "visible", true)
    compare(textOf(pane), "one (Terminal)\n\na note", "a category the label shows is not repeated")
    fakeModel.cursor = 2
    tryCompare(pane, "visible", true)
    compare(textOf(pane), "Gamescope\nGame", "a category that is only a substring is kept")
  }

  function test_preview_shows_and_filters() {
    var pane = byName(card, "preview")
    verify(pane !== null, "the card must have a preview pane")
    tryCompare(pane, "visible", true)
    var t = textOf(pane)
    verify(t.indexOf("version:") >= 0, "the preview text must be drawn")
    verify(t.indexOf("ctrl-") < 0, "key hints must be filtered out")
  }

  function test_preview_sits_beside_the_list() {
    var pane = byName(card, "preview")
    var lv = find(card, "QQuickListView")
    tryCompare(pane, "visible", true)
    verify(pane.x >= lv.x + lv.width, "the pane must not overlap the list")
    verify(pane.x + pane.width <= card.width + 0.5, "the pane must fit the card")
  }

  function test_preview_hidden_when_narrow() {
    var pane = byName(card, "preview")
    tryCompare(pane, "visible", true)
    win.width = 700
    tryCompare(pane, "visible", false)
  }

  function test_preview_hidden_without_text() {
    failOnWarning(/Binding loop detected/)
    var pane = byName(card, "preview")
    fakeModel.tabName = "Selection"
    fakeModel.cursor = 2
    tryCompare(pane, "visible", false)
  }

  function test_selection_tab_has_no_binding_loop() {
    failOnWarning(/Binding loop detected/)
    var scope = byName(card, "scope")
    fakeModel.tabName = "Selection"
    verify(scope.height > 0)
    win.width = 300; wait(0)
    var narrow = scope.height
    win.width = 800; wait(0)
    verify(narrow > scope.height, "the line wraps at 300 px")
    fakeModel.tabName = "Apps"
    compare(scope.height, 0)
  }

  function centreOf(item) {
    return item.mapToItem(win.contentItem, item.width / 2, item.height / 2)
  }

  function test_row_hover_does_not_move_the_cursor() {
    var lv = find(card, "QQuickListView")
    tryCompare(lv, "count", 3)
    var p = centreOf(lv.itemAtIndex(1))
    mouseMove(win.contentItem, p.x, p.y)
    verify(Qt.colorEqual(lv.itemAtIndex(1).color, card.hoverBackground))
    verify(Qt.colorEqual(lv.itemAtIndex(0).color, Commons.Color.menu.selectedBackground))
    compare(fakeModel.cursor, 0)
  }

  function test_resting_row_is_clear() {
    var lv = find(card, "QQuickListView")
    tryCompare(lv, "count", 3)
    var c = lv.itemAtIndex(1).color
    compare(c.a, 0)
    // The same hue as the selection, not "transparent": a fade from black passes through grey.
    verify(Qt.colorEqual(Qt.rgba(c.r, c.g, c.b, 1), Qt.rgba(card.selectedBg.r, card.selectedBg.g, card.selectedBg.b, 1)))
  }

  function test_tab_hover() {
    var tabs = find(card, "QQuickRow")
    var item = tabs.children[2]
    var text = null
    for (var i = 0; i < item.children.length; i++)
      if (item.children[i].hasOwnProperty("text")) { text = item.children[i]; break }
    var p = centreOf(item)
    mouseMove(win.contentItem, p.x, p.y)
    verify(Qt.colorEqual(text.color, card.fg))
    compare(fakeModel.tabName, "Apps")
  }

  function test_busy_rule_moves() {
    var segment = byName(card, "busySegment")
    Style.reduceMotion = false
    for (var field of ["busy", "reindexing", "inspecting", "checkRunning"]) {
      fakeModel[field] = true
      verify(segment.visible, field + " shows the segment")
      verify(card.busyAnimating, field + " starts motion")
      fakeModel[field] = false
      verify(!segment.visible, field + " hides the segment")
      verify(!card.busyAnimating, field + " stops motion")
    }
  }

  function test_busy_rule_rests_while_hidden() {
    Style.reduceMotion = false
    fakeModel.busy = true
    verify(card.busyAnimating)
    win.visible = false
    try {
      verify(!card.busyAnimating)
    } finally {
      win.visible = true
    }
    verify(card.busyAnimating)
  }

  function test_busy_rule_without_motion() {
    var segment = byName(card, "busySegment")
    var base = byName(card, "busyRuleBase")
    fakeModel.busy = true
    verify(!segment.visible)
    verify(!card.busyAnimating)
    verify(Qt.colorEqual(base.color, Commons.Color.menu.selectedText))
    compare(base.opacity, 1)
    verify(footerText().indexOf("working\u2026") >= 0)
    fakeModel.busy = false
    fakeModel.reindexing = true
    verify(Qt.colorEqual(base.color, Commons.Color.menu.selectedText), "a rebuild still shows as work")
    verify(footerText().indexOf("working\u2026") < 0, "but the keys stay")
  }

  function test_busy_segment_follows_width() {
    var segment = byName(card, "busySegment")
    card.busyProgress = 0.5
    compare(segment.x, 320)
    win.width = 400
    wait(0)
    compare(segment.x, 160)
  }

  function test_busy_card_created_busy() {
    fakeModel.busy = true
    Style.reduceMotion = false
    var second = busyCardComponent.createObject(win.contentItem,
                                                 { width: 800, height: 400, model: fakeModel })
    verify(second !== null)
    try {
      wait(0)
      compare(byName(second, "busySegment").parent.width, 800)
      verify(second.busyAnimating)
    } finally {
      second.destroy()
    }
  }

  function tabLabel(i) {
    var item = find(card, "QQuickRow").children[i]
    for (var k = 0; k < item.children.length; k++)
      if (item.children[k].hasOwnProperty("text")) return item.children[k]
    return null
  }

  function test_tab_labels_carry_counts() {
    compare(tabLabel(3).text, "Selection 2")
    compare(tabLabel(7).text, "Queue ?")
    compare(tabLabel(0).text, "Find")
    var sel = tabLabel(3), q = tabLabel(7)
    fakeModel.selCount = "5"
    fakeModel.queueCount = ""
    compare(sel.text, "Selection 5")
    compare(q.text, "Queue")
  }

  function test_header_reveals_the_active_tab_when_narrow() {
    win.width = 380
    var h = byName(card, "header")
    tryVerify(function () { return h.contentWidth > h.width })
    fakeModel.tabName = "Queue"
    tryCompare(h, "contentX", h.contentWidth - h.width)
    fakeModel.tabName = "Find"
    tryCompare(h, "contentX", 0)
  }

  function test_context_status_and_message_colors() {
    fakeModel.tabName = "Selection"
    fakeModel.query = "ripgrep"
    theRows = [{ kind: "pkg", name: "ripgrep", scope: "system" }]
    tryCompare(byName(card, "contextHint"), "text", "Return Queue for system")
    verify(byName(card, "scopeStatus").text.includes("Home Manager part is missing"))
    fakeModel.userScope = { available: true, note: "First apply claims home.nix" }
    verify(byName(card, "contextHint").text.includes("Ctrl+Return Queue for user"))
    compare(byName(card, "scopeStatus").text, "First apply claims home.nix")
    fakeModel.tabName = "Queue"
    fakeModel.queueTab = true
    verify(byName(card, "contextHint").text.includes("C Check"))
    fakeModel.homeIssue = { status: "unknown", reason: "No answer" }
    compare(byName(card, "queueStatus").text, "Queue incomplete")
    fakeModel.homeIssue = { status: "blocked", reason: "Owned by someone else" }
    fakeModel.queued = 2
    compare(byName(card, "queueStatus").text, "Apply blocked · 2 changes queued")
    fakeModel.queued = 0
    fakeModel.message = "Confirm action"
    var label = byName(card, "messageText")
    compare(label.color, card.fg)
    fakeModel.messageUrgent = true
    compare(label.color, Commons.Color.urgent)
    fakeModel.messageUrgent = false
    fakeModel.message = ""
    fakeModel.homeIssue = null
    fakeModel.queueTab = false
    fakeModel.query = ""
    fakeModel.userScope = { available: false, reason: "Home Manager part is missing" }
  }

  function test_header_fits() {
    var h = byName(card, "header")
    verify(h.implicitWidth <= h.width, "the tab row fits at 800 px")
  }

  function test_flake_head_only_shows_hint() {
    var savedRows = theRows
    try {
      fakeModel.tabName = "Flakes"
      fakeModel.query = "github:owner/repo"
      theRows = [{ kind: "head", label: "flake: /f" }]
      var hint = byName(card, "emptyHint")
      tryCompare(hint, "visible", true)
      compare(hint.text, "RETURN to see what \u201cgithub:owner/repo\u201d offers")
      fakeModel.inspecting = true
      compare(hint.text, "looking at \u201cgithub:owner/repo\u201d\u2026")
    } finally {
      fakeModel.inspecting = false
      fakeModel.query = ""
      fakeModel.tabName = "Apps"
      theRows = savedRows
    }
  }

  // ---- #75: the row you see selected is the row a key acts on ----------

  function realList() { return find(realCard, "QQuickListView") }
  function st(n, onIndex) {
    var apps = []
    for (var i = 0; i < n; i++)
      apps.push({ id: "a" + i, label: "App " + i, category: "Utility", kind: "app", enabled: i === onIndex })
    return JSON.stringify({ ok: true, apps: apps, services: [], packages: [], options: [], drafts: [] })
  }
  function pend(o) {
    var d = { ok: true, total: 1, count: 1, fingerprint: "f1", writing: false,
              pins: { apps: "aa" }, files: [], changes: [], sources: {}, unpinned: { drafts: [] } }
    for (var k in o) d[k] = o[k]
    return JSON.stringify(d)
  }
  function changes3() {
    return [ { marker: "app:a", change: "on", file: "apps", line: "x" },
             { marker: "app:b", change: "on", file: "apps", line: "y" },
             { marker: "app:c", change: "on", file: "apps", line: "z" } ]
  }
  // Run body with the real card shown; always hide it again.
  function withReal(n, body) {
    realCard.visible = true
    try {
      realModel.busy = false
      realModel.checkResult = null
      realModel.checkRunning = false
      realModel.inspected = null
      realModel.showTab("Apps")
      realModel._reader.deliver(st(n, -1))
      tryCompare(realList(), "count", n)
      body()
    } finally {
      realModel.inspected = null
      realModel.checkResult = null
      realModel.checkRunning = false
      realModel.pendingData = null
      realModel.showTab("Apps")
      realCard.visible = false
    }
  }
  // Key order differs between a ListView's modelData and the model's own row.
  function canon(r) {
    if (r === null) return "null"
    var out = []
    Object.keys(r).sort().forEach(function (k) { out.push(k + "=" + JSON.stringify(r[k])) })
    return out.join("|")
  }
  function agree() {
    compare(realList().currentIndex, realModel.cursor, "list follows the cursor")
    compare(canon(realCard.currentRow), canon(realModel.rowAt(realModel.cursor)),
            "preview shows the cursor row")
  }
  function writeAndAnswer(args, answer) {
    verify(realModel.write(args))
    realModel._writer.complete(answer)
    wait(50)
  }

  function test_real_write_same_count() {
    withReal(6, function () {
      realModel.cursor = 2
      writeAndAnswer(["toggle", "app", "a2"], st(6, 2))
      compare(realModel.cursor, 2)
      compare(realList().currentIndex, 2)
      verify(realCard.currentRow.enabled === true, "the new content")
      agree()
    })
  }

  function test_real_write_shrinks_without_crossing() {
    withReal(6, function () {
      realModel.cursor = 2
      writeAndAnswer(["toggle", "app", "a2"], st(4, 2))
      compare(realList().currentIndex, 2)
      agree()
    })
  }

  function test_real_move_during_write() {
    withReal(6, function () {
      realModel.cursor = 2
      verify(realModel.write(["toggle", "app", "a2"]))
      realModel.cursor = 4
      realModel._writer.complete(st(6, 2))
      wait(50)
      compare(realModel.cursor, 4)
      compare(realList().currentIndex, 4)
      agree()
    })
  }

  function queueSetup() {
    realModel.showTab("Queue")
    realModel._pending.deliver(pend({ changes: changes3() }))
    wait(50)
  }

  function test_real_queue_check_row_goes_on_cancel() {
    withReal(6, function () {
      queueSetup()
      realModel.checkResult = null
      realModel.checkRunning = true
      realModel.cursor = realModel.count - 1
      wait(50)
      realModel.cancelCheck()
      realModel._check.finish(143)
      wait(50)
      verify(realModel.cursor < realModel.count, "cursor names a row")
      agree()
    })
  }

  function test_real_queue_check_row_goes_on_invalidate() {
    withReal(6, function () {
      queueSetup()
      realModel.checkRunning = false
      realModel.checkResult = { verdict: "evaluates", fingerprint: "f1" }
      realModel.cursor = realModel.count - 1
      wait(50)
      realModel._pending.deliver(pend({ changes: changes3(), fingerprint: "f2" }))
      wait(50)
      verify(realModel.cursor < realModel.count, "cursor names a row")
      agree()
    })
  }

  function test_real_naming_shrinks_flakes() {
    withReal(6, function () {
      realModel.showTab("Flakes")
      realModel.inspected = { ref: "github:o/r", ok: true, nixosModules: ["a", "b", "c"] }
      realModel.cursor = realModel.count - 1
      verify(realModel.cursor >= 2)
      wait(50)
      realModel.beginNaming()
      wait(50)
      compare(realModel.cursor, 0)
      agree()
    })
  }

  function test_real_shrink_below_cursor() {
    withReal(6, function () {
      realModel.cursor = 5
      writeAndAnswer(["toggle", "app", "a5"], st(4, -1))
      compare(realModel.cursor, 3)
      compare(realList().currentIndex, 3)
      agree()
    })
  }

  function test_real_empty_and_refill() {
    withReal(6, function () {
      realModel.cursor = 2
      realModel._reader.deliver(st(0, -1))
      wait(50)
      realModel._reader.deliver(st(6, -1))
      tryCompare(realList(), "count", 6)
      wait(50)
      compare(realModel.cursor, 0)
      agree()
    })
  }

  function test_real_tab_change_resets() {
    withReal(6, function () {
      realModel.cursor = 3
      realModel.showTab("Services")
      realModel.showTab("Apps")
      compare(realModel.cursor, 0)
      compare(realList().currentIndex, 0)
    })
  }

  // #66: an interrupted write's reason is long; the footer status must stop
  // where the key hints begin.
  function test_long_queue_error_does_not_run_under_the_hints() {
    fakeModel.queued = -1
    fakeModel.queueError = "an earlier write was interrupted (/home/u/.config/nixarchy/apps.nix). To put back what was there before, run: /nix/store/x/bin/nixarchy-pkg recover. If the files look right as they are, run: /nix/store/x/bin/nixarchy-pkg recover --discard."
    try {
      var st = byName(card, "queueStatus"), h = byName(card, "hints")
      verify(st && h)
      var stRight = st.mapToItem(card, st.width, 0).x
      var hLeft = h.mapToItem(card, 0, 0).x
      verify(stRight <= hLeft, "status ends at " + stRight + ", hints start at " + hLeft)
      verify(st.truncated, "the long reason is elided")
    } finally {
      fakeModel.queueError = ""
      fakeModel.queued = 0
    }
  }

  // #62 + #66: the options status sits between the queue status and the hints.
  function test_options_status_between_queue_and_hints() {
    fakeModel.queued = -1
    fakeModel.queueError = "an earlier write was interrupted (/home/u/.config/nixarchy/apps.nix). To put back what was there before, run: nixarchy-pkg recover."
    fakeModel.optionsStatus = "options: system manual"
    try {
      var st = byName(card, "queueStatus"), os = byName(card, "optionsStatus"), h = byName(card, "hints")
      verify(st && os && h && os.visible)
      var right = function (it) { return it.mapToItem(card, it.width, 0).x }
      var left = function (it) { return it.mapToItem(card, 0, 0).x }
      verify(right(st) <= left(os), "queue status ends before the options status")
      verify(right(os) <= left(h), "options status ends before the hints")
    } finally {
      fakeModel.queueError = ""; fakeModel.queued = 0; fakeModel.optionsStatus = ""
    }
  }

  function test_stale_index_and_options_status_do_not_overlap() {
    fakeModel.queued = 0
    fakeModel.indexStale = true
    fakeModel.optionsStatus = "options: reading your flake\u2026"
    try {
      var q = byName(card, "queueStatus"), s = byName(card, "indexAge")
      var o = byName(card, "optionsStatus"), h = byName(card, "hints")
      verify(q && s && o && h && s.visible && o.visible)
      var right = function (it) { return it.mapToItem(card, it.width, 0).x }
      var left = function (it) { return it.mapToItem(card, 0, 0).x }
      verify(right(q) <= left(s), "queue ends before stale index")
      verify(right(s) <= left(o), "stale index ends before options")
      verify(right(o) <= left(h), "options end before hints")
    } finally {
      fakeModel.indexStale = false
      fakeModel.optionsStatus = ""
    }
  }

  // #66 + #69: queue status, index age and key hints share one footer line
  // and never overlap, even with a long reason on the left.
  function test_footer_parts_do_not_overlap() {
    fakeModel.queued = -1
    fakeModel.queueError = "an earlier write was interrupted (/home/u/.config/nixarchy/apps.nix). To put back what was there before, run: nixarchy-pkg recover."
    fakeModel.indexStale = true
    try {
      var st = byName(card, "queueStatus"), ia = byName(card, "indexAge"), h = byName(card, "hints")
      verify(st && ia && h && ia.visible)
      var right = function (it) { return it.mapToItem(card, it.width, 0).x }
      var left = function (it) { return it.mapToItem(card, 0, 0).x }
      verify(right(st) <= left(ia), "queue status ends before the index age")
      verify(right(ia) <= left(h), "index age ends before the hints")
    } finally {
      fakeModel.queueError = ""; fakeModel.queued = 0; fakeModel.indexStale = false
    }
  }

  function test_selection_rows_draw_a_channel_tag() {
    useRows(selRows, "Selection")
    var lv = find(card, "QQuickListView")
    compare(tagsIn(lv.itemAtIndex(0)).map(t => t.text), ["default"])
    compare(tagsIn(lv.itemAtIndex(1)).map(t => t.text), ["other"])
    compare(tagsIn(lv.itemAtIndex(2)).map(t => t.text),
            ["unfree", "broken", "in Apps", "default"])
  }

  function test_version_leads_the_second_column() {
    useRows(selRows, "Selection")
    var lv = find(card, "QQuickListView")
    function second(i) {
      var ts = elidables(lv.itemAtIndex(i), [])
      return ts[ts.length - 1].text
    }
    compare(second(0), "15.2.0  Utility that combines usability")
    compare(second(5), "2.0  ")
    compare(second(1), "")
    compare(second(3), "")
  }

  function test_search_row_shows_its_version() {
    failOnWarning(/Binding loop detected/)
    useRows(versionedSearch, "Selection")
    var pane = byName(card, "preview")
    var lv = find(card, "QQuickListView")
    for (var width of [800, 700]) {
      win.width = width
      tryCompare(pane, "visible", width >= 760); wait(150)
      var delegate = lv.itemAtIndex(0)
      var row = find(delegate, "QQuickRow")
      var ts = elidables(delegate, [])
      var summary = ts[ts.length - 1]
      compare(summary.text, "15.2.0  Utility that combines usability")
      verify(summary.x + summary.width - row.width <= 0.5, "row fits at " + width + " px")
    }
  }

  function test_channel_tag_tones() {
    useRows(selRows, "Selection")
    var lv = find(card, "QQuickListView")
    var other = tagsIn(lv.itemAtIndex(1))[0]
    var steam = tagsIn(lv.itemAtIndex(2))
    verify(other !== undefined, "other has a tag")
    compare(steam.length, 4, "steam has three flags and its channel")
    verify(Qt.colorEqual(other.color, Commons.Color.accent), "other uses accent")
    verify(Qt.colorEqual(steam[0].color, Commons.Color.accent), "unfree stays accent")
    verify(Qt.colorEqual(steam[1].color, Commons.Color.urgent), "broken stays urgent")
    verify(Qt.colorEqual(steam[3].color, card.dim), "default stays dim")
  }

  function test_insecure_tag_is_urgent() {
    useRows(selRows, "Selection")
    var lv = find(card, "QQuickListView")
    var sel = tagsIn(lv.itemAtIndex(6))
    var srch = tagsIn(lv.itemAtIndex(7))
    compare(sel.map(t => t.text), ["unfree", "insecure", "default"])
    verify(Qt.colorEqual(sel[1].color, Commons.Color.urgent), "insecure selection row is urgent")
    compare(srch.map(t => t.text), ["insecure"])
    verify(Qt.colorEqual(srch[0].color, Commons.Color.urgent), "insecure search row is urgent")
  }

  function test_selection_summary_fits_at_800_and_700() {
    failOnWarning(/Binding loop detected/)
    useRows(selRows, "Selection")
    var lv = find(card, "QQuickListView")
    for (var width of [800, 700]) {
      win.width = width
      wait(150)
      for (var i = 0; i < selRows.length; i++) {
        var delegate = lv.itemAtIndex(i)
        verify(delegate !== null, "delegate " + i + " at " + width + " px")
        var row = find(delegate, "QQuickRow")
        var ts = elidables(delegate, [])
        var summary = ts[ts.length - 1]
        verify(summary.x + summary.width - row.width <= 0.5,
               "row " + i + " fits at " + width + " px")
        verify(summary.width >= 0, "row " + i + " has nonnegative width")
      }
    }
  }

  function test_search_row_on_selection_has_no_channel_tag() {
    useRows(selRows, "Selection")
    var lv = find(card, "QQuickListView")
    compare(tagsIn(lv.itemAtIndex(4)).map(t => t.text), ["unfree"])
    useRows(appRows, "Apps")
    compare(tagsIn(lv.itemAtIndex(0)).map(t => t.text), ["unfree", "in Apps"])
    compare(tagsIn(lv.itemAtIndex(1)).map(t => t.text), ["unfree"])
    compare(tagsIn(lv.itemAtIndex(2)).length, 0)
  }

  function glyphOf(i) { return find(find(card, "QQuickListView").itemAtIndex(i), "QQuickRow").children[0].text }
  function lastText(i) { return elidables(find(card, "QQuickListView").itemAtIndex(i), []).pop().text }

  function test_search_marks_selected_packages() {
    fakeModel.query = "x"
    fakeModel.state = { packages: [{ attr: "git", scope: "system" }, { attr: "vlc", scope: "user" }] }
    useRows([{ kind: "pkg", name: "git" }, { kind: "pkg", name: "vlc" }, { kind: "pkg", name: "constructor" }], "Selection")
    compare([glyphOf(0), glyphOf(1), glyphOf(2)], ["\u25a0", "\u25a0", "\u00b7"])
  }

  function test_unfree_and_app_marks_look_the_same_everywhere() {
    useRows([{ id: "a", label: "A", enabled: false, note: "unfree" },
             { id: "b", label: "B", enabled: false, note: "unfree \u2014 Needs the module" },
             { id: "c", label: "C", enabled: false, note: "Ships free cores, not unfree ones" }], 0)
    var lv = find(card, "QQuickListView")
    for (var i = 0; i < 2; i++) {
      var t = tagsIn(lv.itemAtIndex(i))
      compare(t.length, 1); compare(t[0].text, "unfree"); verify(Qt.colorEqual(t[0].color, Commons.Color.accent))
    }
    compare([lastText(0), lastText(1), lastText(2)], ["", "Needs the module", "Ships free cores, not unfree ones"])
    compare(tagsIn(lv.itemAtIndex(2)).length, 0)
    fakeModel.query = "x"
    useRows([{ kind: "pkg", name: "google-chrome", flags: ["unfree", "curated:chrome"] }], "Selection")
    var tags = tagsIn(lv.itemAtIndex(0))
    compare(tags.map(t => t.text), ["unfree", "in Apps"])
    tags.forEach(t => verify(Qt.colorEqual(t.color, Commons.Color.accent)))
  }

  function test_option_text_has_no_markup() {
    fakeModel.query = "x"
    useRows([{ kind: "opt", name: "x.y", type: "boolean", summary: "Enable {command}`git` and {option}`a.b`.",
               preview: "Enable {command}`git`." }], 3)
    compare(lastText(0), "Enable git and a.b.  \u00b7  boolean")
    compare(card.previewText, "Enable git.")
  }

  function test_flake_notes_recede_and_declare_stands_out() {
    useRows([{ kind: "head", label: "h" }, { kind: "note", label: "n" }, { kind: "declare", label: "d" }], "Flakes")
    var lv = find(card, "QQuickListView")
    function color(i) { return elidables(lv.itemAtIndex(i), [])[1].color }  // [0] is the marker
    compare(String(color(1)), String(card.dim)); compare(String(color(2)), String(Commons.Color.accent))
    fakeModel.cursor = 1; verify(Qt.colorEqual(color(1), Commons.Color.menu.selectedText))
    fakeModel.cursor = 2; verify(Qt.colorEqual(color(2), Commons.Color.menu.selectedText))
  }

  // list: the hint while the list has the keyboard; field: while the search
  // field has it. The whole text, so a key that does nothing fails too.
  function test_hint_names_the_keys_that_work_data() {
    var yes = { available: true, reason: "" }
    return [
      { tag: "find app", tab: "Find", query: "g", row: { view: "Apps", id: "a", enabled: false }, list: "Return Turn on" },
      { tag: "find service", tab: "Find", query: "g", row: { view: "Services", id: "a", enabled: true }, list: "Return Turn off" },
      { tag: "find option", tab: "Find", query: "g", row: { view: "Options", name: "a.b", type: "boolean" }, list: "Return Edit" },
      { tag: "find package", tab: "Find", query: "g", user: yes, state: { channel: "unstable" }, row: { view: "Selection", name: "git" },
        list: "Return Queue for system   Ctrl+Return Queue for user   Shift+Return From stable (separate download)" },
      { tag: "find package in Apps", tab: "Find", query: "g", row: { view: "Selection", name: "git", flags: ["curated:git"] }, list: "Return Show in Apps" },
      { tag: "app off", tab: "Apps", row: { id: "a", enabled: false }, list: "Return Turn on" },
      { tag: "service on", tab: "Services", row: { id: "a", enabled: true }, list: "Return Turn off" },
      { tag: "settings", tab: "Apps", row: { id: "a.settings", enabled: false, settings: true }, list: "" },
      { tag: "selection", tab: "Selection", row: { attr: "git", scope: "system" }, list: "Return Remove" },
      { tag: "selection user", tab: "Selection", user: yes, row: { attr: "git", scope: "user" }, list: "Return Remove" },
      { tag: "selection user off", tab: "Selection", row: { attr: "git", scope: "user" }, list: "" },
      { tag: "package", tab: "Selection", query: "g", row: { name: "git", scope: "system" }, list: "Return Queue for system" },
      { tag: "package other channel", tab: "Selection", query: "g", user: yes, state: { channel: "unstable" }, row: { name: "git" },
        list: "Return Queue for system   Ctrl+Return Queue for user   Shift+Return From stable (separate download)" },
      { tag: "package from stable", tab: "Selection", query: "g", state: { channel: "stable" }, row: { name: "git" },
        list: "Return Queue for system   Shift+Return From unstable (separate download)" },
      { tag: "package in Apps", tab: "Selection", query: "g", user: yes, state: { channel: "stable" }, row: { name: "git", flags: ["unfree", "curated:git"] }, list: "Return Show in Apps" },
      { tag: "no results", tab: "Selection", query: "g", list: "" },
      { tag: "option search", tab: "Options", query: "g", row: { name: "a.b", type: "boolean" }, list: "Return Edit" },
      { tag: "option", tab: "Options", row: { path: "a.b", scope: "system" }, list: "Return Edit   Space Remove", field: "Return Edit" },
      { tag: "option user off", tab: "Options", row: { path: "a.b", scope: "user" }, list: "" },
      { tag: "draft", tab: "Drafts", row: { name: "d" }, list: "Return Mark as reviewed" },
      { tag: "flake typed", tab: "Flakes", query: "path:/x", list: "Return Inspect" },
      { tag: "flake typed, list", tab: "Flakes", query: "path:/x", row: { kind: "declared", mine: true, locked: true, flake: true, inspectable: true },
        list: "Return Inspect   Space Remove   U Update", field: "Return Inspect" },
      { tag: "queue checking", tab: "Queue", checking: true, row: { kind: "note", path: null, detail: "" }, list: "" },
      { tag: "queue applying", tab: "Queue", applying: true, list: "" },
      { tag: "flake mine", tab: "Flakes", row: { kind: "declared", mine: true, locked: true, flake: true, inspectable: true },
        list: "Return Inspect   Space Remove   U Update", field: "Return Inspect" },
      { tag: "flake not mine", tab: "Flakes", row: { kind: "declared", mine: false, locked: true, flake: true, inspectable: true },
        list: "Return Inspect   U Update", field: "Return Inspect" },
      { tag: "flake follows", tab: "Flakes", row: { kind: "declared", mine: true, follows: "nixpkgs", locked: true }, list: "Space Remove", field: "" },
      { tag: "flake unlocked source", tab: "Flakes", row: { kind: "declared", mine: true, locked: false, flake: false }, list: "Space Remove", field: "" },
      { tag: "flake not inspectable", tab: "Flakes", row: { kind: "declared", mine: false, locked: true, inspectable: false }, list: "U Update", field: "" },
      { tag: "flake head", tab: "Flakes", row: { kind: "head" }, list: "" },
      { tag: "flake note", tab: "Flakes", row: { kind: "note" }, list: "" },
      { tag: "module", tab: "Flakes", query: "path:/x", inspected: { ok: true }, row: { kind: "module", name: "m" }, list: "Return Show how to use" },
      { tag: "declare", tab: "Flakes", query: "path:/x", inspected: { ok: true }, row: { kind: "declare" }, list: "Return Name it" },
      { tag: "naming", tab: "Flakes", query: "x", naming: true, inspected: { ok: true }, row: { kind: "note" }, list: "" },
      { tag: "queue file", tab: "Queue", row: { kind: "change", path: "/f", detail: "d" }, list: "Return Open file   C Check   Shift+C Dry run", field: "Return Open file" },
      { tag: "queue detail", tab: "Queue", row: { kind: "check", path: null, detail: "d" }, list: "Return Show details   C Check   Shift+C Dry run", field: "Return Show details" },
      { tag: "queue note", tab: "Queue", row: { kind: "note", path: null, detail: "" }, list: "C Check   Shift+C Dry run", field: "" }
    ]
  }
  function test_hint_names_the_keys_that_work(d) {
    fakeModel.query = d.query || ""
    fakeModel.queueTab = d.tab === "Queue"
    fakeModel.state = d.state || {}
    fakeModel.inspected = d.inspected || null
    fakeModel.naming = d.naming === true
    fakeModel.checkRunning = d.checking === true
    fakeModel.applying = d.applying === true
    if (d.user) fakeModel.userScope = d.user
    useRows(d.row ? [d.row] : [], d.tab)
    var hint = byName(card, "contextHint")
    compare(hint.text, d.list)
    card.typing = true
    compare(hint.text, d.field !== undefined ? d.field : d.list)
  }

  function test_find_draws_each_row_as_its_own_tab_does() {
    fakeModel.query = "g"; fakeModel.state = { packages: [{ attr: "git" }] }
    useRows([{ view: "Apps", section: "Apps", id: "git", label: "Git (Tool)", enabled: false, recommended: true, note: "unfree \u2014 note", line: "git.enable = true;" },
             { view: "Options", section: "Options", kind: "opt", name: "git", type: "boolean", set: false, preview: "OPTION git" },
             { view: "Selection", section: "Packages", kind: "pkg", name: "git", flags: ["unfree"], preview: "PACKAGE git" }], "Find")
    var lv = find(card, "QQuickListView"), scope = byName(card, "scopeStatus")
    tryVerify(function () {
      var texts = Array.from(lv.contentItem.children).filter(k => k.visible).map(k => k.text)
      return ["Apps", "Options", "Packages"].every(t => texts.filter(x => x === t).length === 1)
    })
    compare([0, 1, 2].map(i => find(lv.itemAtIndex(i), "QQuickImage").visible), [true, false, false])
    compare(textOf(lv.itemAtIndex(1)), "\u25a1"); compare(textOf(lv.itemAtIndex(2)), "\u25a0", "only the package is in the selection")
    compare(card.tagsOf(theRows[0]), ["recommended", "unfree"])
    verify(card.previewText.includes("git.enable = true;")); compare(scope.text, "")
    fakeModel.cursor = 1; compare(card.previewText, "OPTION git"); compare(scope.text, "")
    fakeModel.cursor = 2; compare(card.previewText, "PACKAGE git"); verify(scope.text.includes("Home Manager part is missing"))
  }
  function test_footer_names_the_keys_of_whoever_has_the_keyboard() {
    var h = byName(card, "hints")
    fakeModel.tabName = "Find"
    compare(h.text, "? keys   a apply   esc close")
    card.typing = true
    win.width = Math.ceil(h.implicitWidth / 0.355); wait(30)
    const lines = h.lineCount
    win.width = 800; wait(0)
    compare(lines, 1, "the typing keys fit at large text")
    compare(h.text, "\u2193 list   tab next   esc close")
    verify(byName(card, "indexAge").text.includes("\u2193 then r to rebuild"))
    fakeModel.query = "g"
    compare(h.text, "\u2193 list   tab next   esc clear")
    fakeModel.naming = true
    compare(h.text, "\u2193 list   tab next   esc back")
  }
  function test_empty_find_says_what_to_type() {
    useRows([], "Find")
    var hint = byName(card, "emptyHint")
    tryCompare(hint, "visible", true)
    verify(["bluetooth", "Apps and Services", "Options", "Packages"].every(w => hint.text.includes(w)), hint.text)
    fakeModel.query = "zzz"
    verify(hint.text.startsWith("nothing matches"))
  }
  function test_find_says_what_is_missing() {
    fakeModel.query = "g"
    useRows([{ view: "Apps", section: "Apps", id: "git", label: "Git", enabled: false }], "Find")
    var line = byName(card, "missingLine")
    compare(line.visible, false)
    try {
      fakeModel.searchLoading = true
      compare(line.text, "Searching options and packages\u2026"); compare(line.visible, true)
      fakeModel.searchLoading = false; fakeModel.searchError = "no search index yet"
      compare(line.text, "Options and packages are missing: no search index yet")
      compare(byName(card, "contextHint").text, "Return Turn on")
      fakeModel.tabName = "Selection"; compare(line.visible, false)
    } finally { fakeModel.searchLoading = false; fakeModel.searchError = "" }
  }

  function test_stale_index_warns_in_package_search_only() {
    fakeModel.query = "x"
    useRows([{ kind: "pkg", name: "git" }], "Selection")
    var line = byName(card, "scopeStatus")
    verify(!line.text.includes("Warnings"))
    fakeModel.indexStale = true
    verify(line.text.includes("Warnings may be missing: the search index is old. R rebuilds it."), line.text)
    verify(line.text.includes("Home Manager part is missing"))
    card.typing = true
    verify(line.text.includes("Esc, then R rebuilds it."), line.text)
    fakeModel.indexNote = "no memory"
    verify(line.text.includes("It was not rebuilt by itself: no memory."), line.text)
    verify(Qt.colorEqual(byName(card, "indexAge").color, Commons.Color.urgent))
    fakeModel.reindexing = true
    verify(Qt.colorEqual(byName(card, "indexAge").color, card.dim), "work under way is not an alarm")
    verify(line.text.includes("Warnings may be missing: the search index is being rebuilt."), line.text)
    verify(!line.text.includes("rebuilds it"), line.text)
    fakeModel.index = { status: "missing" }
    verify(!line.text.includes("Warnings"))
    fakeModel.index = null; fakeModel.tabName = "Apps"
    compare(line.text, "")
  }

  function test_bare_row_is_quiet() {
    failOnWarning(/.?/)
    useRows(selRows, "Selection")
    var delegate = find(card, "QQuickListView").itemAtIndex(3)
    var ts = elidables(delegate, [])
    compare(ts[ts.length - 1].text, "")
  }

  // #62 + #66 + #69: queue status, index age, options status and hints all
  // at once, at 800 px, with a long queue reason: none overlaps another.
  function test_all_four_footer_parts_do_not_overlap() {
    fakeModel.queued = -1
    fakeModel.queueError = "an earlier write was interrupted (/home/u/.config/nixarchy/apps.nix). To put back what was there before, run: nixarchy-pkg recover."
    fakeModel.indexStale = true
    fakeModel.optionsStatus = "options: reading your flake\u2026"
    try {
      var q = byName(card, "queueStatus"), ia = byName(card, "indexAge")
      var o = byName(card, "optionsStatus"), h = byName(card, "hints")
      verify(q && ia && o && h && ia.visible && o.visible)
      var right = function (it) { return it.mapToItem(card, it.width, 0).x }
      var left = function (it) { return it.mapToItem(card, 0, 0).x }
      verify(right(q) <= left(ia), "queue ends before the index age")
      verify(right(ia) <= left(o), "index age ends before the options status")
      verify(right(o) <= left(h), "options status ends before the hints")
    } finally {
      fakeModel.queueError = ""; fakeModel.queued = 0
      fakeModel.indexStale = false; fakeModel.optionsStatus = ""
    }
  }
}
