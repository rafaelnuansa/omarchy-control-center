// node test-layout.js
const assert = require("assert"), fs = require("fs")
const L = new Function(fs.readFileSync(__dirname + "/Layout.js", "utf8").replace(".pragma library", "") + "return {complete, pack, move}")()
const spans = { a: [3, 1], m: [3, 2], b: [1, 1], s: [6, 1] }
const p = L.pack(["a", "m", "b", "s"], spans, 6)
assert.deepStrictEqual(p.slots.b, { x: 0, y: 1, w: 1, h: 1 })
assert.strictEqual(p.rows, 3)
assert.deepStrictEqual(L.move(["a", "b", "c"], "a", "c"), ["b", "c", "a"])
assert.deepStrictEqual(L.move(["a", "b", "c"], "c", "a"), ["c", "a", "b"])
assert.deepStrictEqual(L.complete(["b", "x", "b"], ["a", "b"]), ["b", "a"])
assert.deepStrictEqual(L.complete("junk", ["a"]), ["a"])
console.log("ok")
