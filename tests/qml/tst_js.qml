// The plain JavaScript files, called directly: no form, no model, no process.
import QtQuick
import QtTest
import "OptionValues.js" as Values
import "Rows.js" as Rows

TestCase {
  name: "Js"

  function test_reflow_joins_wrapped_lines_and_drops_markup() {
    compare(Values.reflow(undefined), "")
    compare(Values.reflow("one\r\ntwo\n  three\n \nnext"), "one two three\n\nnext")
    compare(Values.reflow("run {command}`git` now"), "run git now")
    compare(Values.reflow("a\n\n::: {.note}\nb\n:::"), "a\n\nNote: b")
  }

  function test_strings_survive_the_round_trip_data() {
    return ["", "plain", "say \"hi\"", "back\\slash", "a\nb\tc\rd", "${HOME} and $x", "\\${x}", "\\n"]
      .map(function (s) { return { tag: JSON.stringify(s), text: s } })
  }
  function test_strings_survive_the_round_trip(data) {
    compare(Values.decodeString(Values.quoteString(data.text)), data.text)
  }
  function test_a_quoted_string_is_what_nix_reads() {
    compare(Values.quoteString("a\"\\${b}\n"), '"a\\"\\\\\\${b}\\n"')
  }
  function test_only_a_plain_string_decodes_data() {
    return ["", "x", '"x', '"${x}"', '"a" + "b"', '"\\q"', "''x''"].map(function (s) { return { tag: s || "empty", text: s } })
  }
  function test_only_a_plain_string_decodes(data) { compare(Values.decodeString(data.text), null) }

  function test_lists() {
    compare(Values.parseList("[ ]", "string"), [])
    compare(Values.parseList(' [ "a" "b c"\n"d" ] ', "string"), ["a", "b c", "d"])
    compare(Values.parseList("[ 1 -20 0 ]", "integer"), ["1", "-20", "0"])
  }
  function test_a_list_of_anything_else_is_refused_data() {
    return [
      { tag: "no list", value: '"a"', item: "string" },
      { tag: "a name", value: "[ foo ]", item: "string" },
      { tag: "text after an item", value: '[ "a" foo ]', item: "string" },
      { tag: "a number among strings", value: '[ "a" 1 ]', item: "string" },
      { tag: "a string among numbers", value: '[ 1 "a" ]', item: "integer" },
      { tag: "an item of two lines", value: '[ "a\\nb" ]', item: "string" },
      { tag: "an unknown item type", value: "[ 1 ]", item: "float" }
    ]
  }
  function test_a_list_of_anything_else_is_refused(data) { compare(Values.parseList(data.value, data.item), null) }

  function test_which_items_fit_one_per_line() {
    verify(Values.linesHold([])); verify(Values.linesHold(["a", "[ ]"]))
    verify(!Values.linesHold(["a", " "])); verify(!Values.linesHold(["[ ]"]))
  }

  // Beyond 2^53, where a JavaScript number would round.
  function test_decimals_compare_as_text_data() {
    return [["1", "2"], ["9", "10"], ["-1", "0"], ["-10", "-9"], ["-1", "1"], ["18446744073709551614", "18446744073709551615"], [2, "11"]]
      .map(function (p) { return { tag: p.join(" < "), a: p[0], b: p[1] } })
  }
  function test_decimals_compare_as_text(data) {
    verify(Values.decimalLess(data.a, data.b)); verify(!Values.decimalLess(data.b, data.a)); verify(!Values.decimalLess(data.a, data.a))
  }
  function test_minus_zero_is_zero() { verify(!Values.decimalLess("-0", "0")); verify(!Values.decimalLess("0", "-0")) }

  function test_steps_data() {
    return [["9", 1, "10"], ["10", -1, "9"], ["0", -1, "-1"], ["0", 1, "1"], ["-1", 1, "0"], ["-9", -1, "-10"], ["-10", 1, "-9"],
            ["18446744073709551615", 1, "18446744073709551616"], ["", 1, ""], ["1x", 1, "1x"]]
      .map(function (p) { return { tag: "'" + p[0] + "' " + p[1], from: p[0], by: p[1], to: p[2] } })
  }
  function test_steps(data) { compare(Values.stepDecimal(data.from, data.by), data.to) }

  // ---- Rows.js: a plain object stands in for the model

  function model(over) {
    return Object.assign({ searching: false, query: "", results: [], state: {}, naming: false, namingNonFlake: false,
                           namingRef: "", namingName: "", inspected: null, queueError: "", checkResult: null,
                           checkRunning: false, pendingData: null, homeIssue: null, homeIssueReason: "" }, over)
  }
  function labels(over) { return Rows.flakeRows(model(over)).map(function (r) { return r.kind + ": " + r.label }) }
  function texts(over) { return Rows.queueRows(model(over)).map(function (r) { return r.kind + ": " + r.text }) }

  function test_the_app_of_a_package() {
    compare(Rows.appOf({ flags: ["unfree", "curated:chrome"] }), "chrome")
    compare(Rows.appOf({ flags: ["unfree"] }), ""); compare(Rows.appOf({}), "")
  }

  function test_filtered_needs_every_word() {
    var list = [{ id: "a", label: "Big Fish", category: "Games" }, { id: "b", label: "Big" }]
    compare(Rows.filtered(model({ query: "fish" }), list), list, "not searching: all of them")
    compare(Rows.filtered(model({ searching: true, query: " GAMES big " }), list), [list[0]])
  }

  function test_catalogue_groups_in_first_seen_order_with_settings_last() {
    var rows = Rows.catalogueRows(model({}), [{ id: "s", settings: true, category: "B" }, { id: "1", category: "B" },
                                              { id: "2" }, { id: "3", category: "constructor" }, { id: "4", category: "B" }], "apps.nix")
    compare(rows.map(function (r) { return r.id + "/" + r.section }),
            ["1/B", "4/B", "2/other", "3/constructor", "s/settings \u2014 edit in apps.nix"])
  }

  function test_find_rows() {
    var m = model({ searching: true, query: "git", state: { apps: [{ id: "x", label: "X" }, { id: "g", label: "git" }, { id: "gs", label: "git", settings: true }],
                                                          services: [{ id: "gitd" }, { id: "gits", settings: true }, { id: "no" }] },
                    results: [{ kind: "pkg", name: "p", flags: ["curated:x"] }, { kind: "opt", name: "o" }] })
    compare(Rows.findRows(m).map(function (r) { return [r.section, r.view, r.id || r.name, r.recommended === true].join(" ") }),
            ["Apps Apps g false", "Apps Apps x true", "Services Services gitd false", "Options Options o false", "Packages Selection p false"])
    m.searching = false; compare(Rows.findRows(m), [])
  }

  function test_flake_rows_while_naming() {
    var on = { naming: true, namingRef: "github:a/b", namingName: "b", inspected: { ref: "z" } }
    compare(labels(on), ["note: declare github:a/b as inputs.b \u2014 RETURN declares (following this flake's nixpkgs), SHIFT+RETURN without, ESC goes back"])
    on.namingNonFlake = true
    compare(labels(on), ["note: declare github:a/b as inputs.b \u2014 RETURN declares it as a non-flake source"])
  }

  function test_flake_rows_of_an_inspected_flake() {
    compare(labels({ inspected: { ref: "r", ok: false } }), ["head: r", "note: could not read that flake"])
    compare(labels({ inspected: { ref: "r", ok: false, message: "gone", notFlake: true } }),
            ["head: r", "note: gone", "declare: declare this as a non-flake source"])
    compare(labels({ inspected: { ref: "r", nixosModules: ["default"], packages: ["p"], overlays: ["o"], opaque: ["homeModules"], otherCount: 3 } }),
            ["head: r", "module: nixosModules.default", "package: p (package)", "overlay: o (overlay)",
             "note: homeModules \u2014 exists, contents cannot be read", "declare: declare this as an input"])
    compare(labels({ inspected: { ref: "r", declaredAs: "n", nixosModules: ["m"] } }), ["head: inputs.n = r", "module: inputs.n.nixosModules.m"])
    compare(labels({ inspected: { ref: "r", declaredAs: "n", otherCount: 2 } }),
            ["head: inputs.n = r", "note: no nixosModules", "note: 2 packages for other systems, none for this one"])
  }

  function test_flake_rows_of_the_declared_inputs() {
    compare(labels({}), [], "no answer yet")
    compare(labels({ state: { flakeDir: "/f" } }), ["head: flake: /f"])
    var rows = Rows.flakeRows(model({ state: { flakeDir: "/f", flakeFound: false, flakesStale: true,
      flakes: [{ name: "n", url: "u", mine: true, follows: false, locked: true, flake: true, inspectable: true }] } }))
    compare(rows.map(function (r) { return r.kind }), ["head", "note", "note", "declared"])
    verify(rows[1].label.startsWith("no flake.nix here.")); verify(rows[2].label.startsWith("a declared input is missing"))
    compare(rows[3], { kind: "declared", label: "n", name: "n", url: "u", mine: true, follows: false, locked: true, flake: true, inspectable: true })
  }

  function test_queue_check_row_data() {
    return [
      { tag: "evaluates", cr: { verdict: "evaluates" }, text: "evaluates \u2713" },
      { tag: "dry run", cr: { verdict: "evaluates", dryRun: { build: 1, fetch: 2, downloadMiB: 3 }, blocked: [{ label: "a.nix" }, "b"] },
        text: "evaluates \u2713 -- 1 to build, 2 to fetch (3 MiB) -- apply will stop: a.nix was edited in the flake -- apply will stop: b was edited in the flake" },
      { tag: "dry run failed", cr: { verdict: "evaluates", dryRunError: "no" }, text: "evaluates \u2713 -- dry run: no" },
      { tag: "fails", cr: { verdict: "fails" }, text: "fails: " },
      { tag: "fails in a file", cr: { verdict: "fails", summary: "s", at: { file: "f", line: null } }, text: "fails: s (f, as checked)" },
      { tag: "fails at a line", cr: { verdict: "fails", summary: "s", at: { file: "f", line: 2 } }, text: "fails: s (f:2, as checked)" },
      { tag: "superseded", cr: { verdict: "superseded" }, text: "superseded -- press c again" },
      { tag: "unknown", cr: { verdict: "unknown", reason: "r" }, text: "could not check: r" }
    ]
  }
  function test_queue_check_row(data) { compare(texts({ checkResult: data.cr, checkRunning: true }), ["check: " + data.text]) }

  function test_queue_rows() {
    compare(texts({ queueError: "broken", checkRunning: true, pendingData: {} }), ["note: broken"])
    compare(texts({ checkRunning: true }), ["check: checking\u2026 (about a minute) -- ESC cancels"])
    compare(texts({}), [])
    compare(texts({ pendingData: {}, homeIssue: { status: "blocked" }, homeIssueReason: "why" }),
            ["conflict: Apply blocked: why", "note: not pinned: the flake's own files"])
    compare(texts({ pendingData: {}, homeIssue: { status: "unknown" }, homeIssueReason: "why" })[0], "conflict: Queue incomplete: why")
    var rows = Rows.queueRows(model({ pendingData: { writing: true, sources: { apps: "/a" }, unpinned: { drafts: ["d", "e"] },
      changes: [{ marker: "app:x:y", file: "apps", change: "on", lineNo: 3, line: "l" }, { marker: "z", file: "apps", change: "removed" },
                { marker: "q", file: "home", change: "added" }, { marker: "w", file: "apps", change: "odd" }],
      files: [{ label: "A", conflict: "overwrite", hunk: "h" }, { label: "B", conflict: "blocks", explained: false, status: "new", path: "/b" },
              { label: "C", explained: false, status: "dropped", path: "/c" }, { label: "D", explained: false, unmarked: 2 }, { label: "E", explained: false }] } }))
    compare(rows.map(function (r) { return [r.kind, r.text, r.path, r.detail].join("|") }),
            ["conflict|A was edited in the flake -- apply will keep a copy and overwrite it||h",
             "conflict|B was edited in the flake -- apply will stop||",
             "writing|a write is in progress or was interrupted -- the queue may be out of date||",
             "change|x:y on (apps.nix:3)|/a|l", "change|z removed (apps.nix)||", "change|q added (home.nix)||", "change|w odd (apps.nix)||",
             "file|B: new|/b|", "file|C: no longer imported||", "file|D: 2 lines changed||", "file|E: whitespace or comments changed||",
             "note|not pinned: the flake's own files, and drafts: d, e||"])
  }

  // A list rebuilt for a property that does not matter loses the selected row.
  QtObject {
    id: live
    property string queueError: ""
    property var checkResult: null
    property bool checkRunning: false
    property var pendingData: null
    property var homeIssue: null
    property string homeIssueReason: ""
    property int runs: 0
    property var rows: Rows.queueRows(live)
    onRowsChanged: runs++
  }
  function test_a_binding_reruns_only_for_what_was_read() {
    live.queueError = "broken"
    var before = live.runs
    live.pendingData = {}; live.checkRunning = true
    compare(live.runs, before, "an error hides the rest, so the rest is not read")
    live.queueError = ""
    compare(live.runs, before + 1); compare(live.rows.length, 2)
    live.checkRunning = false
    compare(live.runs, before + 2); compare(live.rows.length, 1)
  }

  function test_input_names_data() {
    return [["github:owner/repo/branch", "repo"], ["github:o/re.po?dir=x", "re-po"], ["git+https://h/x/thing.git", "thing"],
            ["https://h/a/v1.tar.gz", "v1"], ["path:/home/me/2fast/", "_2fast"], ["", ""]]
      .map(function (p) { return { tag: p[0] || "empty", ref: p[0], name: p[1] } })
  }
  function test_input_names(data) { compare(Rows.suggestInputName(data.ref), data.name) }

  function test_attribute_names_are_quoted_when_needed() {
    compare(Rows.attrName("a-b'"), "a-b'"); compare(Rows.attrName("1a"), '"1a"')
    compare(Rows.attrName('q"\\${x}'), '"q\\"\\\\\\${x}"')
  }
}
