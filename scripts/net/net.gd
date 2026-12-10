extends Node
## Sessions and the pre-run lobby (autoload: Net).
##
## Ported from Exhibit A (itself from Ferrymen): one place starts and ends sessions, and
## gameplay never knows whether packets go over ENet (LAN / IP) or Steam. Peer 1 is
## always the host.
## - GodotSteam is looked up at runtime, so the project still loads and runs (LAN/IP,
##   solo, headless tests) on machines without the Steam library.
## - The lobby (who's here) lives here, and the host starts every run by sending one
##   config ({map, seed, roster}) that every peer builds the same slide from.

signal session_started
signal session_ended(reason: String)
signal roster_changed
signal run_starting(config: Dictionary)
signal back_to_lobby

enum Backend { OFFLINE, ENET, STEAM }

const DEFAULT_PORT := 24690
const MAX_PLAYERS := 4
## Valve's public test app ("Spacewar") until Wrong Way Up has its own Steamworks app.
const STEAM_APP_ID := 480
const LOBBY_TYPE_FRIENDS_ONLY := 1
const STEAM_INIT_OK := 0
const ENTER_RESPONSE_SUCCESS := 1
## Player colours, from the UI palette (coral, sky, sun, pool).
const COLOURS := [Color("ff5e5b"), Color("3eb8f0"), Color("ffc83d"), Color("19c3c9")]

var port := DEFAULT_PORT
var backend: int = Backend.OFFLINE
var steam: Object = null          ## the GodotSteam singleton, when installed and running
var steam_available := false
var steam_lobby_id := 0
var steam_status := ""

var my_name := "Player"
## Host-authoritative lobby: peer id -> {name, colour}
var roster := {}
var in_run := false
## Lobby choices the host made (shown to everyone): {map, seed}
var lobby_settings := {}


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _end("Could not connect to host."))
	multiplayer.server_disconnected.connect(func(): _end("The host left the game."))
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var user := OS.get_environment("USER")
	my_name = user.capitalize() if user != "" else "Player"
	_init_steam()  # may set my_name to the Steam name
	print(steam_status)


func is_online() -> bool:
	return backend != Backend.OFFLINE


func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


# ---------------- Sessions ----------------

func play_solo() -> void:
	backend = Backend.OFFLINE
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = {1: _my_profile(0)}


func host() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	backend = Backend.ENET
	multiplayer.multiplayer_peer = peer
	_start_hosting()
	return OK


func join(address: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	backend = Backend.ENET
	multiplayer.multiplayer_peer = peer
	return OK


func host_steam() -> Error:
	if not steam_available:
		return ERR_UNAVAILABLE
	steam.createLobby(LOBBY_TYPE_FRIENDS_ONLY, MAX_PLAYERS)
	return OK


func join_steam(lobby_id: int) -> Error:
	if not steam_available:
		return ERR_UNAVAILABLE
	steam.joinLobby(lobby_id)
	return OK


func invite_friends() -> void:
	if steam_available and steam_lobby_id != 0:
		steam.activateGameOverlayInviteDialog(steam_lobby_id)


func leave() -> void:
	_end("")


func _start_hosting() -> void:
	roster = {1: _my_profile(0)}
	in_run = false
	session_started.emit()
	roster_changed.emit()


func _on_connected() -> void:
	session_started.emit()
	_rq_profile.rpc_id(1, {"name": my_name, "look": Cosmetics.saved_look()})


func _end(reason: String) -> void:
	if steam_available and steam_lobby_id != 0:
		steam.leaveLobby(steam_lobby_id)
		steam.clearRichPresence()
		steam_lobby_id = 0
	backend = Backend.OFFLINE
	in_run = false
	roster.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	session_ended.emit(reason)


# ---------------- Lobby ----------------

func _my_profile(slot: int) -> Dictionary:
	return {"name": my_name, "colour": COLOURS[slot % COLOURS.size()], "look": Cosmetics.saved_look()}


@rpc("any_peer", "reliable")
func _rq_profile(profile: Dictionary) -> void:
	if not is_host():
		return
	var peer := multiplayer.get_remote_sender_id()
	if in_run or roster.size() >= MAX_PLAYERS:
		# Mid-run joining comes later; for now late joiners are turned away.
		multiplayer.multiplayer_peer.disconnect_peer(peer)
		return
	roster[peer] = {"name": String(profile.get("name", "Player")).left(20), "colour": _free_colour(),
		"look": Cosmetics.clean(profile.get("look", {}))}
	_ev_roster.rpc(roster, lobby_settings)


## Tell everyone my name or look changed (from the lobby's wardrobe).
func update_profile() -> void:
	if not is_online():
		return
	var profile := {"name": my_name, "look": Cosmetics.saved_look()}
	if is_host():
		_host_update(1, profile)
	else:
		_rq_update.rpc_id(1, profile)


@rpc("any_peer", "reliable")
func _rq_update(profile: Dictionary) -> void:
	if is_host():
		_host_update(multiplayer.get_remote_sender_id(), profile)


func _host_update(peer: int, profile: Dictionary) -> void:
	if in_run or not roster.has(peer):
		return
	roster[peer].name = String(profile.get("name", "Player")).left(20)
	roster[peer].look = Cosmetics.clean(profile.get("look", {}))
	_ev_roster.rpc(roster, lobby_settings)


func _free_colour() -> Color:
	for c in COLOURS:
		var used := false
		for p in roster.values():
			if p.colour == c:
				used = true
		if not used:
			return c
	return Color.WHITE


## Host: change the lobby's map / seed. Everyone sees it.
func set_lobby_settings(settings: Dictionary) -> void:
	if is_host():
		lobby_settings = settings.duplicate()
		if is_online():
			_ev_roster.rpc(roster, lobby_settings)
		else:
			roster_changed.emit()


@rpc("authority", "call_local", "reliable")
func _ev_roster(r: Dictionary, settings: Dictionary) -> void:
	roster = r
	lobby_settings = settings
	roster_changed.emit()


func _on_peer_disconnected(peer: int) -> void:
	if is_host() and roster.has(peer):
		roster.erase(peer)
		_ev_roster.rpc(roster, lobby_settings)


## Host: start a run. Every peer builds the same slide from this config.
func start_run(settings: Dictionary) -> void:
	if not is_host():
		return
	var cfg := settings.duplicate()
	var map_id: String = cfg.get("map", Maps.DEFAULT)
	cfg.map = map_id
	if int(cfg.get("seed", 0)) == 0:
		cfg.seed = Maps.daily_seed(map_id)
	var players: Array = []
	var ids := roster.keys()
	ids.sort()
	for id in ids:
		var p: Dictionary = roster[id].duplicate()
		p.peer = id
		players.append(p)
	cfg.roster = players
	if is_online():
		_ev_start.rpc(cfg)
	else:
		_ev_start(cfg)


@rpc("authority", "call_local", "reliable")
func _ev_start(cfg: Dictionary) -> void:
	in_run = true
	run_starting.emit(cfg)


## Host: everyone back to the lobby.
func return_to_lobby() -> void:
	if not is_host():
		return
	if is_online():
		_ev_lobby.rpc()
	else:
		_ev_lobby()


@rpc("authority", "call_local", "reliable")
func _ev_lobby() -> void:
	in_run = false
	back_to_lobby.emit()


# ---------------- Steam (optional) ----------------

func _init_steam() -> void:
	if DisplayServer.get_name() == "headless":
		steam_status = "Steam disabled in headless mode."
		return
	if not Engine.has_singleton("Steam") or not ClassDB.class_exists("SteamMultiplayerPeer"):
		steam_status = "GodotSteam not installed for this platform. LAN and IP play still work."
		return
	steam = Engine.get_singleton("Steam")
	# embed_callbacks = true: GodotSteam runs Steam's callbacks every frame for us.
	var result: Dictionary = steam.steamInitEx(STEAM_APP_ID, true)
	if int(result.get("status", -1)) != STEAM_INIT_OK:
		steam_status = "Steam not available (%s). LAN and IP play still work." % result.get("verbal", "?")
		return
	steam_available = true
	my_name = steam.getPersonaName()
	steam_status = "Steam: signed in as %s" % my_name
	steam.connect("lobby_created", _on_lobby_created)
	steam.connect("lobby_joined", _on_lobby_joined)
	steam.connect("join_requested", func(lobby_id: int, _friend_id: int): _join_from_invite(lobby_id))
	var args := OS.get_cmdline_args()
	var index := args.find("+connect_lobby")
	if index != -1 and index + 1 < args.size():
		_join_from_invite.call_deferred(args[index + 1].to_int())


func _join_from_invite(lobby_id: int) -> void:
	if backend == Backend.OFFLINE:
		join_steam(lobby_id)


func _on_lobby_created(result: int, lobby_id: int) -> void:
	if result != 1:  # k_EResultOK
		session_ended.emit("Could not create a Steam lobby (error %d)." % result)
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: Error = peer.call("host_with_lobby", lobby_id)
	if err != OK:
		steam.leaveLobby(lobby_id)
		session_ended.emit("Could not host on Steam: %s" % error_string(err))
		return
	steam_lobby_id = lobby_id
	backend = Backend.STEAM
	steam.setLobbyData(lobby_id, "game", "wrong-way-up")
	steam.setRichPresence("connect", "+connect_lobby %d" % lobby_id)
	multiplayer.multiplayer_peer = peer
	_start_hosting()


func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if steam.getLobbyOwner(lobby_id) == steam.getSteamID():
		return  # our own lobby: _on_lobby_created already set it up
	if response != ENTER_RESPONSE_SUCCESS:
		session_ended.emit("Could not join the Steam lobby (response %d)." % response)
		return
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: Error = peer.call("connect_to_lobby", lobby_id)
	if err != OK:
		steam.leaveLobby(lobby_id)
		session_ended.emit("Could not connect over Steam: %s" % error_string(err))
		return
	steam_lobby_id = lobby_id
	backend = Backend.STEAM
	multiplayer.multiplayer_peer = peer
