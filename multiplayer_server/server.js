'use strict';

// Simple one-button matchmaking + relay server for Domain's 2-player mode.
// Any two clients that send `quick_match` are paired together immediately,
// regardless of the mode/map they picked. The first waiting player's chosen
// mode/map is used for the match. The server never simulates the game.

const http = require('http');
const { WebSocketServer, WebSocket } = require('ws');
const WS_OPEN = WebSocket.OPEN;

const PORT = parseInt(process.env.PORT || '8765', 10);
const HOST = process.env.HOST || '0.0.0.0';
const MODES = new Set(['conquest', 'crown']);
const MAP_IDS = new Set([1, 2]);

/** roomId -> { id, mode, mapId, host, guest } */
const rooms = new Map();
/** ws -> { roomId, role, state } */
const clients = new Map();
/** waiting matchmaking entries: { ws, mode, mapId } */
let waiting = [];
let nextRoomId = 1;

function send(ws, payload) {
  if (ws && ws.readyState === WS_OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function parseMode(value) {
  return (typeof value === 'string' && MODES.has(value)) ? value : null;
}

function parseMapId(value) {
  const id = Number(value);
  return (Number.isInteger(id) && MAP_IDS.has(id)) ? id : null;
}

function removeFromWaiting(ws) {
  waiting = waiting.filter((entry) => entry.ws !== ws && entry.ws.readyState === WS_OPEN);
}

function startMatch(host, guest, mode, mapId) {
  const id = 'M' + (nextRoomId++);
  const hostClient = clients.get(host);
  const guestClient = clients.get(guest);
  if (hostClient) {
    hostClient.roomId = id;
    hostClient.role = 'host';
    hostClient.state = 'in_game';
  }
  if (guestClient) {
    guestClient.roomId = id;
    guestClient.role = 'guest';
    guestClient.state = 'in_game';
  }
  rooms.set(id, { id, mode, mapId, host, guest });
  send(host, { type: 'match_start', role: 'host', mode, map_id: mapId });
  send(guest, { type: 'match_start', role: 'guest', mode, map_id: mapId });
  console.log(`[match] ${id} mode=${mode} map=${mapId}`);
}

function cleanupClient(ws) {
  removeFromWaiting(ws);
  const client = clients.get(ws);
  if (!client) return;
  if (client.roomId) {
    const room = rooms.get(client.roomId);
    if (room) {
      const other = room.host === ws ? room.guest : room.host;
      if (other && other.readyState === WS_OPEN) {
        send(other, { type: 'peer_left' });
        const otherClient = clients.get(other);
        if (otherClient) {
          otherClient.roomId = null;
          otherClient.role = null;
          otherClient.state = 'idle';
        }
      }
      rooms.delete(room.id);
      console.log(`[room] ${room.id} closed (peer left)`);
    }
    client.roomId = null;
    client.role = null;
    client.state = 'idle';
  } else if (client.state === 'queued') {
    client.state = 'idle';
  }
}

const httpServer = http.createServer((req, res) => {
  if (req.url === '/health' || req.url === '/') {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Domain multiplayer server OK\n');
    return;
  }
  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('Not found\n');
});

const wss = new WebSocketServer({ server: httpServer });

wss.on('connection', (ws) => {
  clients.set(ws, { roomId: null, role: null, state: 'idle' });

  ws.on('message', (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString('utf8'));
    } catch (_err) {
      send(ws, { type: 'error', message: 'Invalid message' });
      return;
    }
    if (!msg || typeof msg.type !== 'string') {
      send(ws, { type: 'error', message: 'Invalid message' });
      return;
    }
    const client = clients.get(ws);
    if (!client) return;

    if (msg.type === 'quick_match') {
      if (client.state !== 'idle') {
        send(ws, { type: 'error', message: 'Already searching or in a match' });
        return;
      }
      const mode = parseMode(msg.mode);
      const mapId = parseMapId(msg.map_id);
      if (!mode || !mapId) {
        send(ws, { type: 'error', message: 'Invalid mode or map' });
        return;
      }
      // Drop closed/stale waiting clients, then pair with ANY waiting player.
      waiting = waiting.filter((entry) => entry.ws.readyState === WS_OPEN);
      const index = waiting.findIndex((entry) => entry.ws !== ws);
      if (index === -1) {
        waiting.push({ ws, mode, mapId });
        client.state = 'queued';
        send(ws, { type: 'queued', mode, map_id: mapId });
        console.log(`[queue] waiting mode=${mode} map=${mapId}`);
        return;
      }
      const waiter = waiting.splice(index, 1)[0];
      const waiterClient = clients.get(waiter.ws);
      if (waiterClient) {
        waiterClient.state = 'in_room';
      }
      client.state = 'in_room';
      // First player's selected mode/map decides the match.
      startMatch(waiter.ws, ws, waiter.mode, waiter.mapId);
      return;
    }

    if (msg.type === 'leave_room') {
      cleanupClient(ws);
      return;
    }

    if (msg.type === 'relay') {
      if (!client.roomId) {
        send(ws, { type: 'error', message: 'Not in a match' });
        return;
      }
      const room = rooms.get(client.roomId);
      if (!room || !room.guest) {
        return;
      }
      const other = room.host === ws ? room.guest : room.host;
      send(other, { type: 'relay', payload: msg.payload });
      return;
    }
  });

  ws.on('close', () => {
    cleanupClient(ws);
    clients.delete(ws);
  });

  ws.on('error', () => {
    cleanupClient(ws);
  });
});

httpServer.listen(PORT, HOST, () => {
  console.log(`Domain multiplayer server listening on ${HOST}:${PORT}`);
});
