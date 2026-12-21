// CampusVerse CAS — reads title, artist, album and cover art from the song file itself.
// Supports MP3 (ID3v2.2 / 2.3 / 2.4) and M4A / MP4 (iTunes tags). Runs in the admin's browser only.

const ascii = (u8, s, e) => String.fromCharCode(...u8.slice(s, e));
const sniffMime = (u8) => (u8[0] === 0xff && u8[1] === 0xd8 ? 'image/jpeg' : u8[0] === 0x89 && u8[1] === 0x50 ? 'image/png' : u8[0] === 0x52 && u8[1] === 0x49 ? 'image/webp' : null);
const synchsafe = (b, o) => ((b[o] & 0x7f) << 21) | ((b[o + 1] & 0x7f) << 14) | ((b[o + 2] & 0x7f) << 7) | (b[o + 3] & 0x7f);
const clean = (s) => (s || '').replace(/\u0000+$/g, '').replace(/^\uFEFF/, '').trim();

function decodeText(enc, bytes) {
  try {
    if (enc === 1) {
      const le = !(bytes[0] === 0xfe && bytes[1] === 0xff);
      return clean(new TextDecoder(le ? 'utf-16le' : 'utf-16be').decode(bytes));
    }
    if (enc === 2) return clean(new TextDecoder('utf-16be').decode(bytes));
    if (enc === 3) return clean(new TextDecoder('utf-8').decode(bytes));
    return clean(new TextDecoder('windows-1252').decode(bytes));
  } catch (e) { return ''; }
}

// index where an encoded, null-terminated string ends (returns index AFTER the terminator)
function endOfString(u8, start, enc) {
  if (enc === 1 || enc === 2) {
    for (let i = start; i + 1 < u8.length; i += 2) if (u8[i] === 0 && u8[i + 1] === 0) return i + 2;
    return u8.length;
  }
  for (let i = start; i < u8.length; i++) if (u8[i] === 0) return i + 1;
  return u8.length;
}

async function readId3(file, head) {
  const ver = head[3];
  const flags = head[5];
  const size = synchsafe(head, 6);
  const tag = new Uint8Array(await file.slice(10, 10 + size).arrayBuffer());
  let pos = 0;
  if (flags & 0x40) { // extended header
    pos = ver === 4 ? synchsafe(tag, 0) : (((tag[0] << 24) | (tag[1] << 16) | (tag[2] << 8) | tag[3]) >>> 0) + 4;
  }
  const out = {};
  const idLen = ver === 2 ? 3 : 4, hdrLen = ver === 2 ? 6 : 10;
  while (pos + hdrLen <= tag.length) {
    const id = ascii(tag, pos, pos + idLen);
    if (!/^[A-Z0-9]+$/.test(id)) break;
    let fsize;
    if (ver === 2) fsize = (tag[pos + 3] << 16) | (tag[pos + 4] << 8) | tag[pos + 5];
    else if (ver === 4) fsize = synchsafe(tag, pos + 4);
    else fsize = ((tag[pos + 4] << 24) | (tag[pos + 5] << 16) | (tag[pos + 6] << 8) | tag[pos + 7]) >>> 0;
    const body = tag.subarray(pos + hdrLen, pos + hdrLen + fsize);
    pos += hdrLen + fsize;
    if (!fsize) continue;
    const key = { TIT2: 'title', TT2: 'title', TPE1: 'artist', TP1: 'artist', TALB: 'album', TAL: 'album' }[id];
    if (key && !out[key]) out[key] = decodeText(body[0], body.subarray(1));
    if ((id === 'APIC' || id === 'PIC') && !out.cover) {
      const enc = body[0];
      let p = 1;
      if (id === 'APIC') { while (p < body.length && body[p] !== 0) p++; p++; } else p += 3; // mime / format
      p++; // picture type
      p = endOfString(body, p, enc); // description
      const data = body.subarray(p);
      const mime = sniffMime(data);
      if (mime && data.length > 100) out.cover = new Blob([data], { type: mime });
    }
  }
  return out;
}

function kids(u8, s, e) {
  const list = [];
  let p = s;
  while (p + 8 <= e) {
    const dv = new DataView(u8.buffer, u8.byteOffset + p, 8);
    let len = dv.getUint32(0);
    const type = ascii(u8, p + 4, p + 8);
    if (len === 1) { len = Number(new DataView(u8.buffer, u8.byteOffset + p + 8, 8).getBigUint64(0)); list.push({ type, start: p + 16, end: p + len }); }
    else { if (len === 0) len = e - p; list.push({ type, start: p + 8, end: p + len }); }
    if (len < 8) break;
    p += len;
  }
  return list;
}

async function readMp4(file) {
  let pos = 0;
  while (pos < file.size - 8) {
    const dv = new DataView(await file.slice(pos, pos + 16).arrayBuffer());
    let len = dv.getUint32(0), hdr = 8;
    const type = String.fromCharCode(dv.getUint8(4), dv.getUint8(5), dv.getUint8(6), dv.getUint8(7));
    if (len === 1) { len = Number(dv.getBigUint64(8)); hdr = 16; } else if (len === 0) len = file.size - pos;
    if (len < hdr) break;
    if (type === 'moov') {
      const u8 = new Uint8Array(await file.slice(pos + hdr, pos + len).arrayBuffer());
      const udta = kids(u8, 0, u8.length).find((k) => k.type === 'udta');
      const meta = udta && kids(u8, udta.start, udta.end).find((k) => k.type === 'meta');
      const ilst = meta && kids(u8, meta.start + 4, meta.end).find((k) => k.type === 'ilst');
      const out = {};
      if (ilst) {
        for (const item of kids(u8, ilst.start, ilst.end)) {
          const d = kids(u8, item.start, item.end).find((k) => k.type === 'data');
          if (!d) continue;
          const payload = u8.subarray(d.start + 8, d.end);
          if (item.type === '\u00a9nam') out.title = decodeText(3, payload);
          else if (item.type === '\u00a9ART') out.artist = decodeText(3, payload);
          else if (item.type === '\u00a9alb') out.album = decodeText(3, payload);
          else if (item.type === 'covr') { const mime = sniffMime(payload); if (mime) out.cover = new Blob([payload], { type: mime }); }
        }
      }
      return out;
    }
    pos += len;
  }
  return {};
}

export async function readAudioMeta(file) {
  try {
    const head = new Uint8Array(await file.slice(0, 12).arrayBuffer());
    if (head[0] === 0x49 && head[1] === 0x44 && head[2] === 0x33) return await readId3(file, head);
    if (ascii(head, 4, 8) === 'ftyp') return await readMp4(file);
  } catch (e) { /* unreadable tags are fine — we fall back to the file name */ }
  return {};
}

// Best-effort online lookup of cover art when the song has none embedded.
export async function lookupArtwork(title, artist) {
  try {
    const term = encodeURIComponent([title, artist].filter(Boolean).join(' ').trim());
    if (!term) return null;
    const ctl = new AbortController();
    const t = setTimeout(() => ctl.abort(), 6000);
    const r = await fetch(`https://itunes.apple.com/search?term=${term}&media=music&entity=song&limit=1`, { signal: ctl.signal });
    clearTimeout(t);
    if (!r.ok) return null;
    const x = (await r.json()).results?.[0];
    if (!x?.artworkUrl100) return null;
    return { cover_url: x.artworkUrl100.replace('100x100bb', '600x600bb'), title: x.trackName, artist: x.artistName, album: x.collectionName };
  } catch (e) { return null; }
}

export function titleFromFilename(name) {
  return name.replace(/\.[a-z0-9]{2,5}$/i, '').replace(/[_]+/g, ' ').replace(/\s+/g, ' ').trim();
}
