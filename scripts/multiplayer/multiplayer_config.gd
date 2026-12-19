extends Resource
class_name MultiplayerConfig

## WebSocket URL of the Domain multiplayer relay server.
## Use wss://your-domain.example for internet play (recommended) or
## ws://<lan-ip>:8765 for local testing.
@export var server_url: String = "ws://127.0.0.1:8765"
