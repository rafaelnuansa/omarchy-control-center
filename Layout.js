.pragma library

// Saved order first (unknown and repeated keys dropped), then any control it lacks.
function complete(saved, all) {
  var out = []
  var list = Array.isArray(saved) ? saved.concat(all) : all
  list.forEach(function(k) { if (all.indexOf(k) !== -1 && out.indexOf(k) === -1) out.push(k) })
  return out
}

// Each control takes the first free w x h spot, reading left to right, top down.
function pack(keys, spans, cols) {
  var used = {}, slots = {}, rows = 0
  keys.forEach(function(k) {
    var w = spans[k][0], h = spans[k][1]
    for (var y = 0; !slots[k]; y++) {
      for (var x = 0; x + w <= cols && !slots[k]; x++) {
        var free = true
        for (var i = 0; i < w * h; i++)
          if (used[(x + i % w) + "," + (y + Math.floor(i / w))]) free = false
        if (!free) continue
        for (var j = 0; j < w * h; j++) used[(x + j % w) + "," + (y + Math.floor(j / w))] = true
        slots[k] = { x: x, y: y, w: w, h: h }
        rows = Math.max(rows, y + h)
      }
    }
  })
  return { slots: slots, rows: rows }
}

// `key` takes `target`'s place in the order.
function move(order, key, target) {
  var out = order.filter(function(k) { return k !== key })
  out.splice(order.indexOf(target), 0, key)
  return out
}
