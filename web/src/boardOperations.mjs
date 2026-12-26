import { parse, stringify } from 'smol-toml'

// crypto.randomUUID is unavailable when the Studio is opened over LAN HTTP.
export function newId(blocks) {
  let id
  do {
    id = 'card_' + crypto.getRandomValues(new Uint32Array(2)).join('_')
  } while (blocks.some((b) => b.id === id))
  return id
}

export function duplicateBlocks(blocks, originals, destination, wholePage) {
  if (!originals.length || blocks.length + originals.length > 64 || destination < 1 || destination > 12)
    return []
  // Preserve arbitrary nested TOML fields without sharing the original objects.
  const copies = parse(stringify({ block: originals })).block
  for (const copy of copies) {
    copy.id = newId(blocks)
    copy.page = destination
    if (!wholePage) {
      delete copy.row
      delete copy.col
      copy.title += ' 副本'
    }
    blocks.push(copy)
  }
  return copies
}

export function swapPages(blocks, a, b) {
  for (const card of blocks) {
    const page = card.page || 1
    if (page === a) card.page = b
    else if (page === b) card.page = a
  }
}
