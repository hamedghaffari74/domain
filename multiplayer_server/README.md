# Domain multiplayer relay server

Small Node.js WebSocket server for Domain's online 2-player mode.

- **One-button matchmaking:** any two players who press "Find Match" are paired
  together automatically (no room codes, no accounts, no database).
- Relays JSON messages between the two players in a match.
- Host phone runs the authoritative match and sends state snapshots/dispatches
  to the guest. The server does not simulate the game.
- The server only needs a few MB of RAM; one shared VPS can host many matches.

## Requirements

- Node.js 18+ (20 LTS recommended) and npm
- A server that is reachable by both phones:
  - **Internet play (recommended):** a small VPS/cloud server with a public IP
    and a domain name. Use HTTPS/WSS through Caddy or Nginx. Open ports 80/443.
  - **Same Wi-Fi / LAN testing:** run this server on a PC on the same Wi-Fi and
    use `ws://<PC-LAN-IP>:8765`. Allow TCP port 8765 in the PC firewall.
    Android cleartext (`ws://`) must be enabled in the game build for this.

Players do **not** need to be on the same network when both connect to an
internet server: both phones make outbound WebSocket connections to the server.

## Install and run

```bash
cd multiplayer_server
npm install --omit=dev
HOST=0.0.0.0 PORT=8765 node server.js
```

Health check:

```bash
curl http://127.0.0.1:8765/health
# Domain multiplayer server OK
```

Environment variables:

- `PORT` (default `8765`)
- `HOST` (default `0.0.0.0`; behind a reverse proxy use `127.0.0.1`)

## Production setup (Ubuntu + Caddy, automatic HTTPS/WSS)

1. Copy the `multiplayer_server` folder to `/opt/domain-multiplayer` and run
   `npm install --omit=dev` there.
2. Create `/etc/systemd/system/domain-multiplayer.service`:

```ini
[Unit]
Description=Domain multiplayer relay
After=network.target

[Service]
WorkingDirectory=/opt/domain-multiplayer
Environment=HOST=127.0.0.1
Environment=PORT=8765
ExecStart=/usr/bin/node /opt/domain-multiplayer/server.js
Restart=always
RestartSec=3
User=www-data

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now domain-multiplayer
```

3. Point a DNS record (e.g. `game.example.com`) at the VPS and create
   `/etc/caddy/Caddyfile`:

```caddyfile
game.example.com {
    reverse_proxy 127.0.0.1:8765
}
```

```bash
sudo systemctl reload caddy
```

Caddy obtains a TLS certificate automatically and proxies WebSocket upgrades.
To use it in the game, set the default `server_url` in
`resources/configs/multiplayer_config.tres` to `wss://game.example.com`
(before building the APK) or use the small "Change" link in the Two Players
screen and enter `wss://game.example.com`.

Firewall: allow TCP 80 and 443. Do not expose port 8765 publicly when using
the reverse proxy.

## Protocol summary

Client -> server:

- `{"type":"quick_match","mode":"conquest"|"crown","map_id":1|2}` — joins the
  shared waiting pool; the first waiting player's mode/map is used for the match.
- `{"type":"leave_room"}` — leaves the queue/match.
- `{"type":"relay","payload":{...}}` — forwarded to the other player.

Server -> client:

- `queued {mode, map_id}` — waiting for an opponent.
- `match_start {role, mode, map_id}` — paired; `role` is `host` or `guest`.
- `relay {payload}` — forwarded from the other player.
- `peer_left` — the other player left/disconnected.
- `error {message}`

## Notes / limits

- Matches live in memory; restarting the server disconnects active matches.
- No accounts or database are required.
- No anti-cheat: the host device is authoritative for the match simulation.
- For internet play always use `wss://` through a domain with a valid TLS
  certificate (Android blocks or warns on cleartext `ws://` in production).
