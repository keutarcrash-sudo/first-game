// Serveur pour se trouver : associe un code a une partie et relaie les
// messages de connexion WebRTC entre l'hote (id 1) et ses invites (2, 3...).
// Protocole : voir README.md. Il ne transporte aucun message de jeu.
"use strict";

const { WebSocketServer, WebSocket } = require("ws");

const DEFAULT_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const PING_INTERVAL_MS = 25000;
const MAX_PAYLOAD_BYTES = 64 * 1024;
const MAX_CODE_TRIES = 100;

/**
 * Demarre le serveur.
 * @param {object} [options]
 * @param {number} [options.port=8787] Port d'ecoute (0 = port libre).
 * @param {string} [options.codeAlphabet] Caracteres autorises dans un code.
 * @param {number} [options.codeLength=4] Longueur d'un code.
 * @param {number} [options.maxPlayers=3] Joueurs max par salle, hote compris.
 * @param {() => number} [options.rng=Math.random] Tirage dans [0, 1).
 * @returns {Promise<{port: number, close: () => Promise<void>}>}
 */
async function createServer(options = {}) {
  const {
    port = 8787,
    codeAlphabet = DEFAULT_ALPHABET,
    codeLength = 4,
    maxPlayers = 3,
    rng = Math.random,
  } = options;

  /** @type {Map<string, {host: WebSocket, guests: Map<number, WebSocket>, nextId: number, locked: boolean}>} */
  const rooms = new Map();
  const wss = new WebSocketServer({ port, maxPayload: MAX_PAYLOAD_BYTES });
  await new Promise((resolve, reject) => {
    wss.once("listening", resolve);
    wss.once("error", reject);
  });

  function send(ws, obj) {
    if (ws && ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(obj));
  }

  function drawCode() {
    for (let tries = 0; tries < MAX_CODE_TRIES; tries++) {
      let code = "";
      for (let i = 0; i < codeLength; i++) {
        const index = Math.min(codeAlphabet.length - 1, Math.floor(rng() * codeAlphabet.length));
        code += codeAlphabet[index];
      }
      if (!rooms.has(code)) return code;
    }
    return null;
  }

  function normalizeCode(raw) {
    return typeof raw === "string" ? raw.trim().toUpperCase() : "";
  }

  function onCreate(ws) {
    if (ws.room) return send(ws, { type: "error", reason: "bad_request" });
    const code = drawCode();
    if (code === null) return send(ws, { type: "error", reason: "busy" });
    rooms.set(code, { host: ws, guests: new Map(), nextId: 2, locked: false });
    ws.room = code;
    ws.peerId = 1;
    send(ws, { type: "created", code, id: 1 });
  }

  function onJoin(ws, msg) {
    if (ws.room) return send(ws, { type: "error", reason: "bad_request" });
    const code = normalizeCode(msg.code);
    if (!code) return send(ws, { type: "error", reason: "bad_request" });
    const room = rooms.get(code);
    if (!room) return send(ws, { type: "error", reason: "not_found" });
    if (room.locked) return send(ws, { type: "error", reason: "started" });
    if (room.guests.size + 1 >= maxPlayers) return send(ws, { type: "error", reason: "full" });
    const id = room.nextId++;
    room.guests.set(id, ws);
    ws.room = code;
    ws.peerId = id;
    send(ws, { type: "joined", code, id });
    send(room.host, { type: "peer_joined", id });
  }

  function onSignal(ws, msg) {
    const room = ws.room && rooms.get(ws.room);
    if (!room) return send(ws, { type: "error", reason: "bad_request" });
    if (!Number.isInteger(msg.to) || msg.data === undefined) {
      return send(ws, { type: "error", reason: "bad_request" });
    }
    const target = msg.to === 1 ? room.host : room.guests.get(msg.to);
    if (!target || target === ws) return; // id absent : ignore
    send(target, { type: "signal", from: ws.peerId, data: msg.data });
  }

  function onLock(ws) {
    const room = ws.room && rooms.get(ws.room);
    if (room && room.host === ws) room.locked = true;
  }

  function onClose(ws) {
    const room = ws.room && rooms.get(ws.room);
    if (!room) return;
    if (room.host === ws) {
      rooms.delete(ws.room);
      for (const guest of room.guests.values()) {
        send(guest, { type: "host_left" });
        guest.room = null;
      }
    } else if (room.guests.get(ws.peerId) === ws) {
      room.guests.delete(ws.peerId);
      send(room.host, { type: "peer_left", id: ws.peerId });
    }
  }

  wss.on("connection", (ws) => {
    ws.room = null;
    ws.peerId = 0;
    ws.alive = true;
    ws.on("pong", () => { ws.alive = true; });
    ws.on("error", () => {});
    ws.on("message", (raw) => {
      let msg;
      try {
        msg = JSON.parse(raw.toString());
      } catch (_e) {
        return send(ws, { type: "error", reason: "bad_request" });
      }
      if (msg === null || typeof msg !== "object") {
        return send(ws, { type: "error", reason: "bad_request" });
      }
      switch (msg.type) {
        case "create": return onCreate(ws);
        case "join": return onJoin(ws, msg);
        case "signal": return onSignal(ws, msg);
        case "lock": return onLock(ws);
        default: return send(ws, { type: "error", reason: "bad_request" });
      }
    });
    ws.on("close", () => onClose(ws));
  });

  // Ping regulier : garde la connexion ouverte et chasse les sockets morts.
  const pingTimer = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.alive) { ws.terminate(); continue; }
      ws.alive = false;
      ws.ping();
    }
  }, PING_INTERVAL_MS);

  return {
    port: wss.address().port,
    close: () => new Promise((resolve) => {
      clearInterval(pingTimer);
      for (const ws of wss.clients) ws.terminate();
      wss.close(() => resolve());
    }),
  };
}

module.exports = { createServer };

if (require.main === module) {
  const port = Number(process.env.PORT) || 8787;
  createServer({ port }).then((server) => {
    console.log(`Serveur pour se trouver pret sur le port ${server.port}`);
    const stop = () => server.close().then(() => process.exit(0));
    process.on("SIGINT", stop);
    process.on("SIGTERM", stop);
  });
}
