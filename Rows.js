.pragma library
// The rows each tab lists, for PkgModel.qml. The builders get the model itself
// and read a property only where they need it: a binding reruns for each
// property read, and a list rebuilt for nothing loses the selected row (#75).

// The app that already covers this package, or "".
function appOf(row) {
  const flag = (row.flags || []).find(f => f.indexOf("curated:") === 0)
  return flag === undefined ? "" : flag.slice(8)
}

// Every way to get what was typed, best first: a fixed order, not a rank.
// An app joins the list when one of its packages matched, and only such an
// app is recommended: the index links no services or options.
function findRows(model) {
  if (!model.searching) return []
  const linked = new Set(model.results.map(appOf)), apps = model.state.apps || [], named = new Set(filtered(model, apps))
  const as = (view, section, list) => list.map(r => Object.assign({}, r, { view: view, section: section }))
  return as("Apps", "Apps", [...named].concat(apps.filter(a => linked.has(a.id) && !named.has(a)))
              .filter(a => a.settings !== true)
              .map(a => linked.has(a.id) ? Object.assign({}, a, { recommended: true }) : a))
    .concat(as("Services", "Services", filtered(model, model.state.services || []).filter(s => s.settings !== true)),
            as("Options", "Options", model.results.filter(r => r.kind === "opt")),
            as("Selection", "Packages", model.results.filter(r => r.kind === "pkg")))
}

// The Flakes tab draws one of two things, and never a mix: what is
// declared, or what a flakeref turned out to contain. `kind` says which
// sort of row it is, because they answer to different keys -- a declared
// input can be removed, an inspected one can be declared, and the lines
// that are only there to be read answer to neither.
function flakeRows(model) {
  if (model.naming)
    return [{ kind: "note",
              label: "declare " + model.namingRef + " as inputs." + model.namingName
                   + (model.namingNonFlake
                      ? " \u2014 RETURN declares it as a non-flake source"
                      : " \u2014 RETURN declares (following this flake's nixpkgs), SHIFT+RETURN without, ESC goes back") }]
  if (model.inspected !== null) {
    var rows = [{ kind: "head", label: model.inspected.declaredAs
                  ? "inputs." + model.inspected.declaredAs + " = " + model.inspected.ref : model.inspected.ref }]
    if (model.inspected.ok === false) {
      rows.push({ kind: "note", label: model.inspected.message || "could not read that flake" })
      if (model.inspected.notFlake === true)
        rows.push({ kind: "declare", label: "declare this as a non-flake source" })
      return rows
    }
    var mods = model.inspected.nixosModules || []
    if (mods.length > 0) {
      for (var i = 0; i < mods.length; i++)
        rows.push({ kind: "module", name: mods[i], label: (model.inspected.declaredAs ? "inputs." + model.inspected.declaredAs + "." : "") + "nixosModules." + mods[i] })
    } else {
      rows.push({ kind: "note", label: "no nixosModules" })
    }
    var pkgs = model.inspected.packages || []
    for (var p = 0; p < pkgs.length; p++)
      rows.push({ kind: "package", name: pkgs[p], label: pkgs[p] + " (package)" })
    var overlays = model.inspected.overlays || []
    for (var o = 0; o < overlays.length; o++)
      rows.push({ kind: "overlay", name: overlays[o], label: overlays[o] + " (overlay)" })
    if (pkgs.length === 0 && model.inspected.otherCount > 0)
      rows.push({ kind: "note", label: model.inspected.otherCount + " packages for other systems, none for this one" })
    // Named, never drawn as an empty list. `nix flake show` types
    // nixosModules and leaves every other module namespace opaque, so
    // "none" and "cannot tell" are different answers and must read that
    // way.
    var op = model.inspected.opaque || []
    for (var j = 0; j < op.length; j++)
      rows.push({ kind: "note", label: op[j] + " \u2014 exists, contents cannot be read" })
    if (!model.inspected.declaredAs)
      rows.push({ kind: "declare", label: "declare this as an input" })
    return rows
  }
  var have = model.state.flakes || []
  if (model.state.flakeDir === undefined) return []   // no answer yet
  var out = [{ kind: "head", label: "flake: " + model.state.flakeDir }]
  if (model.state.flakeFound === false)
    out.push({ kind: "note", label: "no flake.nix here. The panel and nixarchy-apply both use"
              + " NIXARCHY_FLAKE (programs.nixarchy.flake sets it); it must be set in the"
              + " session the shell runs in, not only in a terminal." })
  if (model.state.flakesStale)
    out.push({ kind: "note", label: "a declared input is missing from flake.lock -- the next apply locks it" })
  return out.concat(have.map(function (f) {
    return { kind: "declared", label: f.name, name: f.name, url: f.url,
             mine: f.mine, follows: f.follows, locked: f.locked,
             flake: f.flake, inspectable: f.inspectable }
  }))
}

// The Queue tab. The model builds every text; the view only draws it.
function queueRows(model) {
  var out = []
  if (model.queueError) {
    out.push({ kind: "note", text: model.queueError, path: null, detail: "" })
    return out
  }
  var cr = model.checkResult
  if (cr) {
    var t
    if (cr.verdict === "evaluates") {
      t = "evaluates \u2713"
      if (cr.dryRun)
        t += " -- " + cr.dryRun.build + " to build, " + cr.dryRun.fetch
           + " to fetch (" + cr.dryRun.downloadMiB + " MiB)"
      if (cr.dryRunError) t += " -- dry run: " + cr.dryRunError
      var bl = cr.blocked || []
      for (var b = 0; b < bl.length; b++)
        t += " -- apply will stop: " + (bl[b].label || bl[b]) + " was edited in the flake"
    } else if (cr.verdict === "fails") {
      t = "fails: " + (cr.summary || "")
      if (cr.at) t += " (" + cr.at.file + (cr.at.line !== null && cr.at.line !== undefined ? ":" + cr.at.line : "") + ", as checked)"
    } else if (cr.verdict === "superseded") {
      t = "superseded -- press c again"
    } else {
      t = "could not check: " + (cr.reason || "")
    }
    out.push({ kind: "check", verdict: cr.verdict, text: t, path: null, detail: cr.error || cr.reason || "" })
  } else if (model.checkRunning) {
    out.push({ kind: "check", verdict: "running", text: "checking\u2026 (about a minute) -- ESC cancels", path: null, detail: "" })
  }
  var pd = model.pendingData
  if (!pd) return out
  if (model.homeIssue)
    out.push({ kind: "conflict", path: null, detail: model.homeIssueReason,
               text: (model.homeIssue.status === "blocked" ? "Apply blocked: " : "Queue incomplete: ") + model.homeIssueReason })
  var files = pd.files || []
  var i
  for (i = 0; i < files.length; i++) {
    var f = files[i]
    if (f.conflict === "overwrite")
      out.push({ kind: "conflict", path: null, detail: f.hunk || "",
                 text: f.label + " was edited in the flake -- apply will keep a copy and overwrite it" })
    else if (f.conflict === "blocks")
      out.push({ kind: "conflict", path: null, detail: f.hunk || "",
                 text: f.label + " was edited in the flake -- apply will stop" })
  }
  if (pd.writing === true)
    out.push({ kind: "writing", path: null, detail: "",
               text: "a write is in progress or was interrupted -- the queue may be out of date" })
  var verbs = { on: "on", off: "off", added: "added", removed: "removed", modified: "changed" }
  var changes = pd.changes || []
  for (i = 0; i < changes.length; i++) {
    var c = changes[i]
    var name = String(c.marker).replace(/^[^:]*:/, "")
    var where = c.file + ".nix" + (typeof c.lineNo === "number" ? ":" + c.lineNo : "")
    var live = (c.change === "on" || c.change === "added" || c.change === "modified")
    out.push({ kind: "change", detail: c.line || "",
               text: name + " " + (verbs[c.change] || c.change) + " (" + where + ")",
               path: live && pd.sources && pd.sources[c.file] ? pd.sources[c.file] : null })
  }
  for (i = 0; i < files.length; i++) {
    var g = files[i]
    if (g.explained !== false) continue
    var what = g.status === "new" ? "new"
             : g.status === "dropped" ? "no longer imported"
             : g.unmarked > 0 ? g.unmarked + " lines changed"
             : "whitespace or comments changed"
    out.push({ kind: "file", text: g.label + ": " + what, detail: g.hunk || "",
               path: g.status === "dropped" ? null : (g.path || null) })
  }
  var dr = (pd.unpinned && pd.unpinned.drafts) || []
  out.push({ kind: "note", path: null, detail: "",
             text: "not pinned: the flake's own files" + (dr.length > 0 ? ", and drafts: " + dr.join(", ") : "") })
  return out
}

function filtered(model, list) {
  if (!model.searching) return list
  var words = model.query.trim().toLowerCase().split(/\s+/)
  return list.filter(function (r) {
    var hay = (String(r.id || "") + " " + String(r.label || "") + " "
               + String(r.category || "")).toLowerCase()
    return words.every(function (w) { return hay.indexOf(w) >= 0 })
  })
}

// Each row gains `section`, the header it is drawn under. Grouped by
// category in first-seen order, file order within a group: a ListView
// section is drawn at every change of value, so headers A, B, A would
// otherwise show A twice. Settings rows go last: they configure an app
// and cannot be turned on themselves.
function catalogueRows(model, list, file) {
  // Object.create(null): a category called "constructor" must not find
  // Object.prototype's.
  var f = filtered(model, list), order = [], groups = Object.create(null), conf = []
  f.forEach(function (r) {
    if (r.settings === true) {
      conf.push(Object.assign({}, r, { section: "settings \u2014 edit in " + file }))
      return
    }
    var c = r.category || "other"
    if (!groups[c]) { groups[c] = []; order.push(c) }
    groups[c].push(Object.assign({}, r, { section: c }))
  })
  var out = []
  order.forEach(function (c) { out = out.concat(groups[c]) })
  return out.concat(conf)
}

// The import line is shown, never written. Which host file it belongs
// in is the part this cannot know -- flake_base guesses a directory
// from the hostname, which is neither the nixosConfigurations attribute
// nor an import site -- so it says so rather than guessing.
//
// The input's name is suggested from the ref's STRUCTURE, never its last
// segment: the last segment of github:owner/repo/release-25.05 is the
// branch, and that is what used to be written into the system flake as
// the input's name (#29). The person confirms or edits it first.
function suggestInputName(ref) {
  var r = String(ref || "").replace(/[?#].*$/, "").replace(/\/+$/, "")
  var m = r.match(/^(?:github|gitlab|sourcehut):([^\/]+)\/([^\/]+)/)
  var name = m ? m[2] : r.replace(/^.*[\/:]/, "")
  name = name.replace(/\.git$/, "").replace(/\.(?:tar\.gz|tar\.xz|tar\.bz2|tgz|zip)$/, "")
  name = name.replace(/[^A-Za-z0-9_-]/g, "-")
  if (/^[0-9]/.test(name)) name = "_" + name
  return name
}

function attrName(s) {
  s = String(s)
  return /^[A-Za-z_][A-Za-z0-9_'-]*$/.test(s) ? s
    : '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\$\{/g, "\\${") + '"'
}
