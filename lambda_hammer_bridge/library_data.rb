# encoding: UTF-8
# Catalogo delle entità Source più comuni.
#   :shape  forma del segnaposto: :player (ingombro del giocatore 32x32x72), :light, :spot,
#           :sun, :cube (16), :small (8), :prop, :npc (32x32x72), :sound
#   :kv     proprietà predefinite (si possono cambiare con "Imposta entità…")

module Andrea
  module VmfExporter
    ENTITY_CATALOG = [
      ['Giocatore', [
        ['info_player_start', 'Partenza giocatore (giocatore singolo)', :player, {}],
        ['info_player_deathmatch', 'Partenza deathmatch (HL2DM)', :player, {}],
        ['info_player_terrorist', 'Partenza terroristi (CS)', :player, {}],
        ['info_player_counterterrorist', 'Partenza antiterroristi (CS)', :player, {}],
        ['info_player_teamspawn', 'Partenza squadra (TF2)', :player, { 'TeamNum' => '2' }],
        ['info_landmark', 'Punto di riferimento per il cambio mappa', :small, { 'targetname' => 'landmark1' }]
      ]],
      ['Luci', [
        ['light', 'Luce puntiforme', :light, { '_light' => '255 255 255 200' }],
        ['light_spot', 'Faretto (direzione = asse rosso)', :spot,
         { '_light' => '255 255 255 400', '_inner_cone' => '30', '_cone' => '45', '_exponent' => '1' }],
        ['light_environment', 'Sole e luce ambiente (una per mappa)', :sun,
         { '_light' => '255 255 255 200', '_ambient' => '150 150 180 20', 'pitch' => '-45' }],
        ['light_dynamic', 'Luce dinamica', :light, { '_light' => '255 255 255 200', 'distance' => '256' }],
        ['env_cubemap', 'Cubemap (riflessi)', :small, {}],
        ['env_sun', 'Disco del sole nel cielo', :sun, { 'size' => '16', 'rendercolor' => '255 255 220' }],
        ['env_fog_controller', 'Nebbia', :cube,
         { 'fogenable' => '1', 'fogcolor' => '128 128 128', 'fogstart' => '512', 'fogend' => '4096' }],
        ['shadow_control', 'Direzione e colore delle ombre', :small,
         { 'color' => '64 64 64', 'distance' => '75' }]
      ]],
      ['Modelli', [
        ['prop_static', 'Modello statico', :prop, { 'model' => 'models/props_c17/oildrum001.mdl', 'solid' => '6' }],
        ['prop_physics', 'Modello con fisica', :prop, { 'model' => 'models/props_c17/oildrum001.mdl' }],
        ['prop_dynamic', 'Modello animato', :prop, { 'model' => 'models/props_c17/oildrum001.mdl', 'solid' => '6' }]
      ]],
      ['Armi e oggetti (HL2)', [
        ['weapon_crowbar', 'Piede di porco', :small, {}],
        ['weapon_pistol', 'Pistola', :small, {}],
        ['weapon_smg1', 'Mitraglietta SMG1', :small, {}],
        ['weapon_shotgun', 'Fucile a pompa', :small, {}],
        ['weapon_physcannon', 'Gravity gun', :small, {}],
        ['item_healthkit', 'Kit medico', :small, {}],
        ['item_battery', 'Batteria della tuta', :small, {}],
        ['item_ammo_pistol', 'Munizioni pistola', :small, {}],
        ['item_suit', 'Tuta HEV', :small, {}]
      ]],
      ['NPC (HL2)', [
        ['npc_citizen', 'Cittadino', :npc, {}],
        ['npc_combine_s', 'Soldato Combine', :npc, {}],
        ['npc_metropolice', 'Polizia metropolitana', :npc, {}],
        ['npc_zombie', 'Zombi', :npc, {}],
        ['npc_headcrab', 'Headcrab', :small, {}],
        ['info_node', 'Nodo di navigazione per gli NPC', :small, {}]
      ]],
      ['Team Fortress 2', [
        ['item_healthkit_small', 'Kit medico piccolo', :small, {}],
        ['item_healthkit_medium', 'Kit medico medio', :small, {}],
        ['item_healthkit_full', 'Kit medico grande', :small, {}],
        ['item_ammopack_small', 'Munizioni piccole', :small, {}],
        ['item_ammopack_medium', 'Munizioni medie', :small, {}],
        ['item_ammopack_full', 'Munizioni grandi', :small, {}],
        ['team_control_point', 'Punto di controllo', :cube,
         { 'targetname' => 'cp1', 'point_printname' => 'Punto 1', 'point_index' => '0', 'point_default_owner' => '0' }],
        ['team_control_point_master', 'Gestore dei punti di controllo', :cube, { 'targetname' => 'cp_master' }],
        ['team_round_timer', 'Timer del round', :cube, { 'timer_length' => '600', 'start_paused' => '0', 'show_in_hud' => '1' }],
        ['item_teamflag', 'Valigetta / bandiera (CTF)', :small, { 'TeamNum' => '2', 'targetname' => 'flag_red' }],
        ['tf_gamerules', 'Regole di gioco TF2', :cube, { 'targetname' => 'tf_gamerules' }],
        ['info_observer_point', 'Punto di vista spettatore', :small, { 'TeamNum' => '0' }],
        ['tf_logic_arena', 'Modalità Arena', :cube, {}],
        ['tf_logic_koth', 'Modalità King of the Hill', :cube, { 'timer_length' => '180', 'unlock_point' => '30' }]
      ]],
      ['Logica e suoni', [
        ['info_target', 'Bersaglio / punto di riferimento', :small, { 'targetname' => 'bersaglio1' }],
        ['info_teleport_destination', 'Destinazione del teletrasporto', :player, { 'targetname' => 'destinazione1' }],
        ['logic_auto', 'Esegue azioni all\'avvio della mappa', :cube, { 'spawnflags' => '1' }],
        ['logic_relay', 'Relè (inoltra azioni)', :cube, { 'targetname' => 'rele1' }],
        ['logic_timer', 'Timer', :cube, { 'RefireTime' => '5' }],
        ['ambient_generic', 'Suono', :sound, { 'message' => 'ambient/levels/canals/windchime2.wav', 'health' => '10', 'radius' => '1250' }],
        ['game_text', 'Testo a schermo', :cube, { 'message' => 'Ciao!', 'x' => '-1', 'y' => '0.6', 'holdtime' => '3' }],
        ['point_teleport', 'Teletrasporto di un oggetto', :small, {}]
      ]]
    ].freeze

    # Entità brush: si applicano a un gruppo selezionato.
    BRUSH_CATALOG = [
      ['func_detail', 'Dettaglio (non blocca la visibilità)', {}, nil],
      ['func_brush', 'Brush attivabile/disattivabile', { 'Solidity' => '0' }, nil],
      ['func_illusionary', 'Brush senza collisione', {}, nil],
      ['func_wall_toggle', 'Muro attivabile', {}, nil],
      ['func_door', 'Porta scorrevole', { 'speed' => '100', 'lip' => '0', 'movedir' => '0 0 0', 'wait' => '4' }, nil],
      ['func_door_rotating', 'Porta a battente', { 'speed' => '100', 'distance' => '90', 'wait' => '4' }, nil],
      ['func_button', 'Pulsante', { 'speed' => '5', 'wait' => '3', 'spawnflags' => '1025' }, nil],
      ['func_breakable', 'Brush distruttibile', { 'health' => '20', 'material' => '0' }, nil],
      ['func_physbox', 'Brush con fisica', {}, nil],
      ['func_rotating', 'Brush rotante', { 'maxspeed' => '100', 'spawnflags' => '65' }, nil],
      ['trigger_once', 'Trigger (una volta)', { 'spawnflags' => '1' }, 'tools/toolstrigger'],
      ['trigger_multiple', 'Trigger (ripetibile)', { 'spawnflags' => '1', 'wait' => '1' }, 'tools/toolstrigger'],
      ['trigger_hurt', 'Zona che fa danno', { 'damage' => '10', 'damagetype' => '0', 'spawnflags' => '1' }, 'tools/toolstrigger'],
      ['trigger_teleport', 'Zona di teletrasporto', { 'target' => 'destinazione1', 'spawnflags' => '1' }, 'tools/toolstrigger'],
      ['trigger_push', 'Zona che spinge', { 'speed' => '400', 'pushdir' => '0 0 0', 'spawnflags' => '1' }, 'tools/toolstrigger'],
      ['trigger_changelevel', 'Cambio mappa', { 'map' => 'nome_mappa', 'landmark' => 'landmark1' }, 'tools/toolstrigger'],
      ['func_buyzone', 'Zona acquisti (CS)', { 'TeamNum' => '2' }, 'tools/toolstrigger'],
      ['func_bomb_target', 'Sito bomba (CS)', {}, 'tools/toolstrigger'],
      ['func_respawnroom', 'Stanza di rinascita (TF2)', { 'TeamNum' => '2' }, 'tools/toolstrigger'],
      ['func_respawnroomvisualizer', 'Barriera della stanza di rinascita (TF2)',
       { 'respawnroomname' => 'respawn_red', 'solid_to_enemies' => '1' }, 'overlays/no_entry'],
      ['func_regenerate', 'Armadietto rigenerazione (TF2)', { 'TeamNum' => '0' }, 'tools/toolstrigger'],
      ['trigger_capture_area', 'Area di cattura del punto (TF2)',
       { 'area_cap_point' => 'cp1', 'area_time_to_cap' => '10', 'team_cancap_2' => '1', 'team_cancap_3' => '1' }, 'tools/toolstrigger'],
      ['func_capturezone', 'Zona di consegna valigetta (TF2)', { 'TeamNum' => '2' }, 'tools/toolstrigger'],
      ['func_nobuild', 'Zona senza costruzioni (TF2)', {}, 'tools/toolstrigger'],
      ['func_upgradestation', 'Stazione potenziamenti (MvM)', {}, 'tools/toolstrigger']
    ].freeze

    # Materiali "tools" e "dev" più usati, sempre disponibili nell'elenco.
    COMMON_MATERIALS = %w(
      tools/toolsnodraw tools/toolsskybox tools/toolsclip tools/toolsplayerclip tools/toolsnpcclip
      tools/toolstrigger tools/toolsinvisible tools/toolsblocklight tools/toolshint tools/toolsskip
      tools/toolsareaportal tools/toolsblack tools/toolsoccluder
      dev/dev_measuregeneric01 dev/dev_measuregeneric01b dev/dev_measurewall01a dev/dev_measurewall01c
      dev/dev_measurecrate01 dev/dev_measurecrate02 dev/graygrid dev/reflectivity_30 dev/reflectivity_50
    ).freeze
  end
end
