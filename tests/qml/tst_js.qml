// The plain JavaScript files, called directly: no form, no model, no process.
import QtQuick
import QtTest
import "OptionValues.js" as Values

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
}
