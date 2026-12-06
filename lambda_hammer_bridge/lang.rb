# encoding: UTF-8
# Lingua dell'interfaccia: italiano (predefinito) o inglese.
# Ogni testo è scritto nelle due lingue: tr('Testo italiano', 'English text').

module Andrea
  module VmfExporter
    LANG_PREFS = 'Andrea_VmfExporter'.freeze

    def self.lang
      @lang ||= Sketchup.read_default(LANG_PREFS, 'lang', 'it').to_s == 'en' ? 'en' : 'it'
    end

    def self.lang=(l)
      @lang = l.to_s == 'en' ? 'en' : 'it'
      Sketchup.write_default(LANG_PREFS, 'lang', @lang)
    end

    def self.en?
      lang == 'en'
    end

    def self.tr(it, en)
      en? ? en : it
    end

    def self.yes
      tr('Sì', 'Yes')
    end

    def self.no
      'No'
    end

    # Etichette inglesi delle categorie e delle entità della Libreria.
    CATEGORY_EN = {
      'Giocatore' => 'Player', 'Luci' => 'Lights', 'Modelli' => 'Models',
      'Armi e oggetti (HL2)' => 'Weapons and items (HL2)', 'NPC (HL2)' => 'NPCs (HL2)',
      'Team Fortress 2' => 'Team Fortress 2', 'Logica e suoni' => 'Logic and sounds'
    }.freeze

    ENTITY_EN = {
      'info_player_start' => 'Player start (single player)',
      'info_player_deathmatch' => 'Deathmatch spawn (HL2DM)',
      'info_player_terrorist' => 'Terrorist spawn (CS)',
      'info_player_counterterrorist' => 'Counter-terrorist spawn (CS)',
      'info_player_teamspawn' => 'Team spawn (TF2)',
      'info_landmark' => 'Landmark for level changes',
      'light' => 'Point light',
      'light_spot' => 'Spotlight (direction = red axis)',
      'light_environment' => 'Sun and ambient light (one per map)',
      'light_dynamic' => 'Dynamic light',
      'env_cubemap' => 'Cubemap (reflections)',
      'env_sun' => 'Sun disc in the sky',
      'env_fog_controller' => 'Fog',
      'shadow_control' => 'Shadow direction and colour',
      'prop_static' => 'Static model',
      'prop_physics' => 'Physics model',
      'prop_dynamic' => 'Animated model',
      'weapon_crowbar' => 'Crowbar',
      'weapon_pistol' => 'Pistol',
      'weapon_smg1' => 'SMG1',
      'weapon_shotgun' => 'Shotgun',
      'weapon_physcannon' => 'Gravity gun',
      'item_healthkit' => 'Health kit',
      'item_battery' => 'Suit battery',
      'item_ammo_pistol' => 'Pistol ammo',
      'item_suit' => 'HEV suit',
      'npc_citizen' => 'Citizen',
      'npc_combine_s' => 'Combine soldier',
      'npc_metropolice' => 'Metro police',
      'npc_zombie' => 'Zombie',
      'npc_headcrab' => 'Headcrab',
      'info_node' => 'NPC navigation node',
      'item_healthkit_small' => 'Small health kit',
      'item_healthkit_medium' => 'Medium health kit',
      'item_healthkit_full' => 'Large health kit',
      'item_ammopack_small' => 'Small ammo pack',
      'item_ammopack_medium' => 'Medium ammo pack',
      'item_ammopack_full' => 'Large ammo pack',
      'team_control_point' => 'Control point',
      'team_control_point_master' => 'Control point master',
      'team_round_timer' => 'Round timer',
      'item_teamflag' => 'Intelligence / flag (CTF)',
      'tf_gamerules' => 'TF2 game rules',
      'info_observer_point' => 'Spectator viewpoint',
      'tf_logic_arena' => 'Arena mode',
      'tf_logic_koth' => 'King of the Hill mode',
      'info_target' => 'Target / reference point',
      'info_teleport_destination' => 'Teleport destination',
      'logic_auto' => 'Fires actions when the map starts',
      'logic_relay' => 'Relay (forwards actions)',
      'logic_timer' => 'Timer',
      'ambient_generic' => 'Sound',
      'game_text' => 'On-screen text',
      'point_teleport' => 'Teleports an object',
      'func_detail' => 'Detail (does not block visibility)',
      'func_brush' => 'Toggleable brush',
      'func_illusionary' => 'Non-solid brush',
      'func_wall_toggle' => 'Toggleable wall',
      'func_door' => 'Sliding door',
      'func_door_rotating' => 'Swinging door',
      'func_button' => 'Button',
      'func_breakable' => 'Breakable brush',
      'func_physbox' => 'Physics brush',
      'func_rotating' => 'Rotating brush',
      'trigger_once' => 'Trigger (once)',
      'trigger_multiple' => 'Trigger (repeatable)',
      'trigger_hurt' => 'Damage zone',
      'trigger_teleport' => 'Teleport zone',
      'trigger_push' => 'Push zone',
      'trigger_changelevel' => 'Level change',
      'func_buyzone' => 'Buy zone (CS)',
      'func_bomb_target' => 'Bomb site (CS)',
      'func_respawnroom' => 'Respawn room (TF2)',
      'func_respawnroomvisualizer' => 'Respawn room barrier (TF2)',
      'func_regenerate' => 'Resupply locker (TF2)',
      'trigger_capture_area' => 'Control point capture area (TF2)',
      'func_capturezone' => 'Intelligence capture zone (TF2)',
      'func_nobuild' => 'No-build zone (TF2)',
      'func_upgradestation' => 'Upgrade station (MvM)'
    }.freeze

    def self.entity_label(classname, it_label)
      en? ? (ENTITY_EN[classname] || it_label) : it_label
    end

    def self.category_label(it_label)
      en? ? (CATEGORY_EN[it_label] || it_label) : it_label
    end
  end
end
