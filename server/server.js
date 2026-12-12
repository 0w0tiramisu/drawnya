// Drawnya 中繼伺服器
// 連線流程：
//   1. 客戶端連上 WebSocket，第一則訊息送文字 {"t":"join","room":"123456","role":"host"|"guest"}
//   2. 房主 → 伺服器的二進位訊息：[1 byte 長度 n][n bytes 加入者代號][內容]，n = 0 代表送給所有人
//      加入者 → 伺服器的二進位訊息：[內容]，會轉給房主
//   3. 伺服器 → 房主的二進位訊息：[1 byte 長度][加入者代號][內容]；伺服器 → 加入者：[內容]
//   4. 狀態通知用文字訊息：ready / up / down / err；房主可送 {"t":"kick","id":"..."} 踢掉某位加入者
const http = require('http');
const crypto = require('crypto');
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8080;
const MAX_GUESTS = 8;
const MAX_ROOMS = 500;
const MAX_PAYLOAD = 64 * 1024 * 1024;

const rooms = new Map(); // code -> { host: ws, guests: Map(id -> ws) }
const failures = new Map(); // ip -> { count, since }

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'content-type': 'text/plain; charset=utf-8' });
  res.end('drawnya relay ok\n');
});

const wss = new WebSocketServer({ server, maxPayload: MAX_PAYLOAD });

function sendText(ws, obj) {
  if (ws.readyState === 1) ws.send(JSON.stringify(obj));
}

function fail(ws, msg) {
  sendText(ws, { t: 'err', m: msg });
  setTimeout(() => ws.close(), 100);
}

function tooManyFailures(ip) {
  const now = Date.now();
  const f = failures.get(ip);
  if (!f || now - f.since > 60_000) return false;
  return f.count >= 20;
}

function noteFailure(ip) {
  const now = Date.now();
  const f = failures.get(ip);
  if (!f || now - f.since > 60_000) failures.set(ip, { count: 1, since: now });
  else f.count += 1;
}

wss.on('connection', (ws, req) => {
  const ip = (req.headers['x-forwarded-for'] || '').split(',')[0].trim() || req.socket.remoteAddress || '?';
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });
  ws.on('error', () => {});

  let st = null; // { code, role, id }

  ws.on('message', (data, isBinary) => {
    if (!st) {
      if (isBinary) return ws.close();
      let m;
      try { m = JSON.parse(data.toString()); } catch { return ws.close(); }
      if (!m || m.t !== 'join' || typeof m.room !== 'string' || !/^[0-9]{6}$/.test(m.room)) {
        return fail(ws, '代碼格式不正確');
      }
      if (m.role === 'host') {
        if (rooms.has(m.room)) return fail(ws, '這個代碼已被使用，請重新建立房間');
        if (rooms.size >= MAX_ROOMS) return fail(ws, '伺服器忙碌中，請稍後再試');
        rooms.set(m.room, { host: ws, guests: new Map() });
        st = { code: m.room, role: 'host' };
        sendText(ws, { t: 'ready' });
      } else if (m.role === 'guest') {
        if (tooManyFailures(ip)) return fail(ws, '嘗試次數過多，請稍後再試');
        const room = rooms.get(m.room);
        if (!room) {
          noteFailure(ip);
          return fail(ws, '找不到這個房間代碼');
        }
        if (room.guests.size >= MAX_GUESTS) return fail(ws, '房間已滿');
        const id = crypto.randomBytes(4).toString('hex');
        room.guests.set(id, ws);
        st = { code: m.room, role: 'guest', id };
        sendText(ws, { t: 'ready' });
        sendText(ws, { t: 'up' });
        sendText(room.host, { t: 'up', id });
      } else {
        fail(ws, '身分不正確');
      }
      return;
    }

    const room = rooms.get(st.code);
    if (!room) return;

    if (!isBinary) {
      if (st.role !== 'host') return;
      let m;
      try { m = JSON.parse(data.toString()); } catch { return; }
      if (m && m.t === 'kick' && typeof m.id === 'string') {
        const g = room.guests.get(m.id);
        if (g) g.close();
      }
      return;
    }

    if (st.role === 'guest') {
      const idb = Buffer.from(st.id, 'utf8');
      sendBinary(room.host, Buffer.concat([Buffer.from([idb.length]), idb, data]));
    } else {
      if (data.length < 1) return;
      const n = data[0];
      if (data.length < 1 + n) return;
      const payload = data.subarray(1 + n);
      if (n === 0) {
        for (const g of room.guests.values()) sendBinary(g, payload);
      } else {
        const id = data.subarray(1, 1 + n).toString('utf8');
        const g = room.guests.get(id);
        if (g) sendBinary(g, payload);
      }
    }
  });

  ws.on('close', () => {
    if (!st) return;
    const room = rooms.get(st.code);
    if (!room) return;
    if (st.role === 'host') {
      if (room.host !== ws) return;
      rooms.delete(st.code);
      for (const g of room.guests.values()) {
        sendText(g, { t: 'down' });
        g.close();
      }
    } else if (room.guests.get(st.id) === ws) {
      room.guests.delete(st.id);
      sendText(room.host, { t: 'down', id: st.id });
    }
  });
});

function sendBinary(ws, buf) {
  if (ws && ws.readyState === 1) ws.send(buf, { binary: true });
}

setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws.isAlive) { ws.terminate(); continue; }
    ws.isAlive = false;
    ws.ping();
  }
  const now = Date.now();
  for (const [ip, f] of failures) if (now - f.since > 60_000) failures.delete(ip);
}, 30_000);

server.listen(PORT, () => console.log('drawnya relay listening on ' + PORT));
