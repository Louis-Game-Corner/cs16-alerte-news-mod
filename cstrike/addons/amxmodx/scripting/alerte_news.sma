/*
 * =====================================================================
 *  ALERTE NEWS - Media Duel                                   v1.1
 *  A Counter-Strike 1.6 mod for AMX Mod X
 *  Author : LouisGameCorner
 * =====================================================================
 *
 *  CONCEPT
 *  At the start of every round, one player per team (Terrorist and
 *  Counter-Terrorist) becomes the team's field REPORTER. The two
 *  reporters compete for ratings ("audimat") by filming spectacular
 *  actions with their camera and by staying alive until the end of
 *  the round.
 *
 *  REQUIREMENTS
 *  - AMX Mod X 1.8.3 or newer (1.9 / 1.10 recommended)
 *  - Modules enabled in configs/modules.ini:
 *      engine, fun, fakemeta, hamsandwich, cstrike
 *  - Language file: data/lang/alerte_news.txt
 *
 *  CVARS
 *    alerte_news_enable     1    Enable the mod (applied at next round)
 *    alerte_news_duel_time  30   Final duel time limit, in seconds
 *    alerte_news_debug      0    Write debug lines in the AMXX log
 *
 *  CHAT COMMANDS
 *    /journaliste  /alerte  /alertenews  /anews   -> opens the menu
 *
 *  See CHANGELOG.md for the list of changes.
 * =====================================================================
 */

#include <amxmodx>
#include <engine>
#include <fun>
#include <fakemeta>
#include <hamsandwich>
#include <cstrike>

#pragma tabsize 4

#if AMXX_VERSION_NUM < 183
    #error Alerte News requires AMX Mod X 1.8.3 or newer (1.9 / 1.10 recommended).
#endif

/* ---------------------------------------------------------------------
 *  Plugin information
 * ------------------------------------------------------------------- */
#define PLUGIN  "Alerte News - Duel Mediatique"
#define VERSION "1.1"
#define AUTHOR  "LouisGameCorner"

/* ---------------------------------------------------------------------
 *  Constants
 * ------------------------------------------------------------------- */

// Task identifiers. Tasks tied to a player use "BASE + player id".
#define TASK_HUD        1000    // repeating camera HUD refresh
#define TASK_ASSIGN     1100    // delayed reporter assignment
#define TASK_DUEL       1200    // final duel countdown (1 tick / second)
#define TASK_RECHECK    1300    // survivor re-check after a disconnect
#define TASK_EQUIP      2000    // + id : delayed re-equip of a reporter
#define TASK_WELCOME    3000    // + id : welcome message on join

// Team indexes returned by get_user_team()
#define TEAM_T          1
#define TEAM_CT         2

// Gameplay values
#define SPEED_NORMAL    275.0   // reporter speed while not filming
#define SPEED_FILMING   185.0   // reporter speed while filming
#define BONUS_SURVIVOR  15      // ratings bonus for a surviving reporter
#define BONUS_DUELWIN   25      // ratings bonus for winning the final duel
#define P228_CLIP       13      // P228 magazine size
#define P228_MAX_BPAMMO 52      // P228 maximum backpack ammo

// Camera detection
#define CAM_MAX_DIST    2500.0  // max filming distance (units)
#define CAM_MIN_DOT     0.82    // min dot product (~35 degrees half-angle)

/* ---------------------------------------------------------------------
 *  Global state
 * ------------------------------------------------------------------- */

// Per-player state
new bool:g_IsJournalist[33];    // is the player a reporter this round?
new bool:g_IsFilming[33];       // is the camera recording (REC)?
new bool:g_HasVipModel[33];     // did we force the VIP model on this player?
new g_TimesJournalist[33];      // how many times the player was a reporter
new g_Audimat[33];              // personal ratings this round
new g_EnemyFilmTicks[33];       // consecutive HUD ticks with an enemy framed

// Per-team state (index 1 = T, 2 = CT)
new g_TeamReporter[3];          // current reporter of each team
new g_TeamAudimat[3];           // ratings of each team this round

// Round / mod state
new bool:g_ModActive;           // mod state latched at the start of the round
new bool:g_RoundOver;           // true between Round_End and the next round
new bool:g_FinalDuel;           // true while the final reporters' duel runs
new g_DuelTimeLeft;             // seconds left in the final duel

// Misc
new g_MaxPlayers;
new g_MsgSetFOV, g_MsgScreenFade;
new g_pcvEnable, g_pcvDuelTime, g_pcvDebug;

// Models used by the reporter
new const MODEL_VIP_NAME[]  = "vip";
new const MODEL_VIP[]       = "models/player/vip/vip.mdl";
new const MODEL_CAM_P[]     = "models/p_tripmine.mdl";

/* =====================================================================
 *  PLUGIN INITIALISATION
 * =================================================================== */

/**
 * Precaches every model and sound used by the plugin.
 */
public plugin_precache() {
    precache_model(MODEL_VIP);
    precache_model(MODEL_CAM_P);
    precache_sound("buttons/blip1.wav");
    precache_sound("weapons/dryfire_pistol.wav");
    precache_sound("buttons/bell1.wav");
    precache_sound("buttons/button9.wav");
    precache_sound("alerte_news/role_reporter.wav");
    precache_sound("alerte_news/breaking_news.wav");
}

/**
 * Registers cvars, commands, events, hooks and the repeating HUD task.
 */
public plugin_init() {
    register_plugin(PLUGIN, VERSION, AUTHOR);
    register_dictionary("alerte_news.txt");

    g_MaxPlayers = get_maxplayers();

    // --- Cvars ---
    g_pcvEnable   = register_cvar("alerte_news_enable", "1");
    g_pcvDuelTime = register_cvar("alerte_news_duel_time", "30");
    g_pcvDebug    = register_cvar("alerte_news_debug", "0");

    // --- Chat / console commands opening the menu ---
    register_clcmd("say /journaliste",       "Cmd_Menu");
    register_clcmd("say /alerte",            "Cmd_Menu");
    register_clcmd("say /alertenews",        "Cmd_Menu");
    register_clcmd("say /anews",             "Cmd_Menu");
    register_clcmd("say_team /journaliste",  "Cmd_Menu");
    register_clcmd("say_team /alerte",       "Cmd_Menu");
    register_clcmd("say_team /alertenews",   "Cmd_Menu");
    register_clcmd("say_team /anews",        "Cmd_Menu");
    register_clcmd("alerte_menu",            "Cmd_Menu");

    // --- Ham Sandwich hooks ---
    RegisterHam(Ham_Spawn, "player", "Fwd_PlayerSpawn_Post", 1);
    RegisterHam(Ham_Player_PreThink, "player", "Fwd_PlayerPreThink");

    // Reporters can never pick up weapons lying on the ground.
    RegisterHam(Ham_Touch, "weaponbox", "Fwd_WeaponTouch");
    RegisterHam(Ham_Touch, "armoury_entity", "Fwd_WeaponTouch");
    // A dropped shield is its own entity ("weapon_shield"), not a weaponbox.
    // The engine's register_touch is used because it only needs the
    // classname (no virtual table lookup, so it cannot fail at load time).
    register_touch("weapon_shield", "player", "Touch_Shield");

    // The camera uses the knife slot: the knife itself must never attack.
    RegisterHam(Ham_Weapon_PrimaryAttack, "weapon_knife", "Fwd_BlockKnifeAttack");
    RegisterHam(Ham_Weapon_SecondaryAttack, "weapon_knife", "Fwd_BlockKnifeAttack");

    // Reporters cannot use (rescue) hostages.
    RegisterHam(Ham_Use, "hostage_entity", "Fwd_HostageUse");

    // --- Game events ---
    register_event("DeathMsg", "Event_DeathMsg", "a");
    register_event("CurWeapon", "Event_CurWeapon", "be", "1=1");
    register_event("HLTV", "Event_NewRound", "a", "1=0", "2=0");

    register_logevent("Event_RoundEnd", 2, "1=Round_End");
    register_logevent("Event_BombPlanted", 3, "2=Planted_The_Bomb");
    register_logevent("Event_BombDefused", 3, "2=Defused_The_Bomb");
    register_logevent("Event_BombExploded", 6, "3=Target_Bombed");
    register_logevent("Event_HostageRescued", 3, "2=Rescued_A_Hostage");

    // --- Message ids used for the camera effects ---
    g_MsgSetFOV = get_user_msgid("SetFOV");
    g_MsgScreenFade = get_user_msgid("ScreenFade");

    // --- Camera HUD refresh (every 0.4 s) ---
    set_task(0.4, "Task_CameraHUD", TASK_HUD, _, _, "b");
}

/**
 * Called once all configs are executed: latch the initial mod state.
 */
public plugin_cfg() {
    g_ModActive = (get_pcvar_num(g_pcvEnable) != 0);
}

/* =====================================================================
 *  CLIENT CONNECTION
 * =================================================================== */

/**
 * Resets the state of a player entering the server and schedules the
 * welcome message that advertises the menu.
 */
public client_putinserver(id) {
    ResetPlayerState(id);
    g_TimesJournalist[id] = 0;

    if (!is_user_bot(id)) {
        set_task(10.0, "Task_Welcome", TASK_WELCOME + id);
    }
}

/**
 * Cleans up a leaving player and re-checks who is still alive, because
 * a disconnect never triggers a DeathMsg event.
 */
public client_disconnected(id) {
    remove_task(TASK_WELCOME + id);
    remove_task(TASK_EQUIP + id);

    if (g_TeamReporter[TEAM_T] == id) g_TeamReporter[TEAM_T] = 0;
    if (g_TeamReporter[TEAM_CT] == id) g_TeamReporter[TEAM_CT] = 0;

    ResetPlayerState(id);

    if (g_ModActive && !g_RoundOver) {
        remove_task(TASK_RECHECK);
        set_task(0.3, "Task_Recheck", TASK_RECHECK);
    }
}

/**
 * Clears every per-player flag (not the reporter rotation counter).
 */
ResetPlayerState(id) {
    g_IsJournalist[id] = false;
    g_IsFilming[id] = false;
    g_HasVipModel[id] = false;
    g_Audimat[id] = 0;
    g_EnemyFilmTicks[id] = 0;
}

/**
 * Welcome message shown a few seconds after joining.
 */
public Task_Welcome(taskid) {
    new id = taskid - TASK_WELCOME;
    if (!is_user_connected(id) || !g_ModActive) return;

    client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_WELCOME");
}

/**
 * Re-evaluates the survivors after a disconnect.
 */
public Task_Recheck() {
    CheckSurvivors(0);
}

/* =====================================================================
 *  ROUND FLOW
 * =================================================================== */

/**
 * Fired at the beginning of every round (HLTV event).
 * - latches the enable cvar
 * - restores the previous reporters to normal soldiers
 * - schedules the new reporter assignment
 */
public Event_NewRound() {
    g_ModActive = (get_pcvar_num(g_pcvEnable) != 0);
    g_RoundOver = false;
    StopFinalDuel();

    g_TeamAudimat[TEAM_T] = 0;
    g_TeamAudimat[TEAM_CT] = 0;
    g_TeamReporter[TEAM_T] = 0;
    g_TeamReporter[TEAM_CT] = 0;

    for (new id = 1; id <= g_MaxPlayers; id++) {
        new bool:wasReporter = g_IsJournalist[id];

        g_IsJournalist[id] = false;
        g_IsFilming[id] = false;
        g_Audimat[id] = 0;
        g_EnemyFilmTicks[id] = 0;

        if (is_user_connected(id) && (wasReporter || g_HasVipModel[id])) {
            RestoreNormalSoldier(id);
        }
    }

    remove_task(TASK_ASSIGN);
    if (g_ModActive) {
        set_task(0.3, "Task_AssignReporters", TASK_ASSIGN);
    }
}

/**
 * Gives a former reporter his normal look back: camera view, FOV,
 * screen filter, and his own player model (chosen in the CS menu).
 */
RestoreNormalSoldier(id) {
    if (!is_user_bot(id)) set_view(id, CAMERA_NONE);
    ResetVisualEffectsOnly(id);

    if (g_HasVipModel[id]) {
        cs_reset_user_model(id);    // back to the model the player picked
        g_HasVipModel[id] = false;
    }
}

/**
 * Delayed assignment (after the round started, so players are spawned).
 */
public Task_AssignReporters() {
    if (!g_ModActive) return;

    AssignReporterForTeam(TEAM_T, "TERRORIST");
    AssignReporterForTeam(TEAM_CT, "CT");
}

/**
 * Picks the human player of the team who has been reporter the fewest
 * times (fair rotation). If the team only has bots, a random one is used.
 */
AssignReporterForTeam(teamIdx, const teamName[]) {
    new players[32], num, bestCandidate = 0, minTimes = 99999;
    get_players(players, num, "ae", teamName);
    if (num == 0) return;

    for (new i = 0; i != num; i++) {
        new id = players[i];
        if (!is_user_bot(id) && g_TimesJournalist[id] < minTimes) {
            minTimes = g_TimesJournalist[id];
            bestCandidate = id;
        }
    }
    if (bestCandidate == 0) bestCandidate = players[random(num)];

    g_IsJournalist[bestCandidate] = true;
    g_TimesJournalist[bestCandidate]++;
    g_TeamReporter[teamIdx] = bestCandidate;

    if (!is_user_bot(bestCandidate)) {
        client_cmd(bestCandidate, "spk alerte_news/role_reporter");
        set_hudmessage(255, 220, 0, -1.0, 0.32, 1, 0.1, 4.0, 0.1, 0.2, 2);
        show_hudmessage(bestCandidate, "%L", bestCandidate, "ANEWS_ROLE_HUD");
        client_print_color(bestCandidate, print_team_default, "^4[%L]^1 %L",
            bestCandidate, "ANEWS_PREFIX", bestCandidate, "ANEWS_ROLE_CHAT");
    }
    EquipJournalist(bestCandidate);
}

/**
 * End of round (log event "Round_End").
 * - gives the survivor bonus
 * - shows the news flash on screen
 * - prints the score recap in the chat of every player
 */
public Event_RoundEnd() {
    if (!g_ModActive || g_RoundOver) return;

    // From now on, no more alerts / HUD / points until the next round.
    g_RoundOver = true;
    StopFinalDuel();

    new repT = g_TeamReporter[TEAM_T], repCT = g_TeamReporter[TEAM_CT];
    new nameT[32], nameCT[32];
    new bool:hasT = FinishReporter(repT, TEAM_T, nameT, charsmax(nameT));
    new bool:hasCT = FinishReporter(repCT, TEAM_CT, nameCT, charsmax(nameCT));

    for (new id = 1; id <= g_MaxPlayers; id++) {
        if (!is_user_connected(id) || is_user_bot(id)) continue;
        ShowRoundRecap(id, hasT, nameT, hasCT, nameCT);
    }
    client_cmd(0, "spk buttons/button9");
}

/**
 * Closes the round for one reporter: survivor bonus, camera switched off.
 *
 * @return  true if the reporter exists (name copied in name[]).
 */
bool:FinishReporter(rep, team, name[], len) {
    if (rep < 1 || !is_user_connected(rep) || !g_IsJournalist[rep]) return false;

    get_user_name(rep, name, len);

    if (is_user_alive(rep)) {
        g_Audimat[rep] += BONUS_SURVIVOR;
        g_TeamAudimat[team] += BONUS_SURVIVOR;
    }
    g_IsFilming[rep] = false;
    ResetVisualEffectsOnly(rep);
    return true;
}

/**
 * Displays the round recap to ONE player, in his own language:
 *  - a big news flash on the HUD (a few seconds)
 *  - three lines in the chat (stay on screen, easy to re-read)
 */
ShowRoundRecap(id, bool:hasT, const nameT[], bool:hasCT, const nameCT[]) {
    new shownT[32], shownCT[32], headline[128];
    new scoreT = g_TeamAudimat[TEAM_T], scoreCT = g_TeamAudimat[TEAM_CT];

    // Name shown when a team had no reporter.
    if (hasT) copy(shownT, charsmax(shownT), nameT);
    else formatex(shownT, charsmax(shownT), "%L", id, "ANEWS_NONE");
    if (hasCT) copy(shownCT, charsmax(shownCT), nameCT);
    else formatex(shownCT, charsmax(shownCT), "%L", id, "ANEWS_NONE");

    // Headline: who won the ratings war?
    if (scoreT == 0 && scoreCT == 0) {
        formatex(headline, charsmax(headline), "%L", id, "ANEWS_HEAD_BLACKOUT");
    } else if (scoreT > scoreCT) {
        formatex(headline, charsmax(headline), "%L", id, "ANEWS_HEAD_WIN_T", shownT);
    } else if (scoreCT > scoreT) {
        formatex(headline, charsmax(headline), "%L", id, "ANEWS_HEAD_WIN_CT", shownCT);
    } else {
        formatex(headline, charsmax(headline), "%L", id, "ANEWS_HEAD_TIE");
    }

    // --- HUD news flash (channel 3, high on the screen) ---
    set_hudmessage(255, 40, 40, -1.0, 0.16, 1, 0.2, 4.5, 0.2, 0.5, 3);
    show_hudmessage(id, "%L^n%s^n^n%L", id, "ANEWS_FLASH_TITLE", headline,
        id, "ANEWS_FLASH_SCORES", shownT, scoreT, shownCT, scoreCT);

    // --- Chat recap ---
    client_print_color(id, print_team_default, "^4[%L]^1 %s", id, "ANEWS_PREFIX", headline);
    client_print_color(id, print_team_red, "^3%L", id, "ANEWS_CHAT_T", shownT, scoreT);
    client_print_color(id, print_team_blue, "^3%L", id, "ANEWS_CHAT_CT", shownCT, scoreCT);
}

/* =====================================================================
 *  REPORTER EQUIPMENT AND RESTRICTIONS
 * =================================================================== */

/**
 * Delayed equip task (the task id carries the player id).
 */
public Task_Equip(taskid) {
    EquipJournalist(taskid - TASK_EQUIP);
}

/**
 * Schedules a re-equip, without stacking several tasks for one player.
 */
ScheduleEquip(id, Float:delay) {
    if (!task_exists(TASK_EQUIP + id)) {
        set_task(delay, "Task_Equip", TASK_EQUIP + id);
    }
}

/**
 * Gives the reporter his kit: camera (knife slot), P228, armor and the
 * VIP look. The C4 is dropped on the ground for his team.
 */
EquipJournalist(id) {
    if (!is_user_alive(id) || !g_IsJournalist[id]) return;

    if (user_has_weapon(id, CSW_C4)) engclient_cmd(id, "drop", "weapon_c4");

    strip_user_weapons(id);
    give_item(id, "weapon_knife");
    give_item(id, "weapon_p228");
    give_item(id, "item_assaultsuit");
    set_user_armor(id, 100);

    // VIP look. The cstrike module remembers the model and re-applies it
    // if the game tries to change it, so no extra hook is needed.
    cs_set_user_model(id, MODEL_VIP_NAME);
    g_HasVipModel[id] = true;

    if (get_user_weapon(id) == CSW_KNIFE) set_pev(id, pev_weaponmodel2, MODEL_CAM_P);
    StopFilmingView(id);
}

/**
 * Reporters cannot buy anything. CS_OnBuyAttempt is the earliest hook:
 * it fires as soon as the buy command is issued, before any money check.
 */
public CS_OnBuyAttempt(id, item) {
    return BlockBuyForReporter(id);
}

/**
 * Second safety net: blocks the purchase right before the item is given.
 */
public CS_OnBuy(id, item) {
    return BlockBuyForReporter(id);
}

BlockBuyForReporter(id) {
    if (g_ModActive && is_user_alive(id) && g_IsJournalist[id]) {
        client_print(id, print_center, "%L", id, "ANEWS_NO_BUY");
        return PLUGIN_HANDLED;
    }
    return PLUGIN_CONTINUE;
}

/**
 * Reporters cannot pick up weapons / items lying on the ground.
 * (hooked on weaponbox and armoury_entity)
 */
public Fwd_WeaponTouch(ent, id) {
    if (id < 1 || id > g_MaxPlayers) return HAM_IGNORED;
    return (is_user_alive(id) && g_IsJournalist[id]) ? HAM_SUPERCEDE : HAM_IGNORED;
}

/**
 * Same rule for a dropped shield (engine touch hook).
 * Returning PLUGIN_HANDLED cancels the touch.
 */
public Touch_Shield(shield, id) {
    if (id < 1 || id > g_MaxPlayers) return PLUGIN_CONTINUE;
    return (is_user_alive(id) && g_IsJournalist[id]) ? PLUGIN_HANDLED : PLUGIN_CONTINUE;
}

/**
 * Reporters cannot rescue hostages (Ham_Use on the hostage entity).
 * Callback arguments: hostage, caller, activator, use type, value.
 */
public Fwd_HostageUse(ent, caller, activator, use_type, Float:value) {
    new id = (caller >= 1 && caller <= g_MaxPlayers) ? caller : activator;

    if (id >= 1 && id <= g_MaxPlayers && is_user_alive(id) && g_IsJournalist[id]) {
        client_print(id, print_center, "%L", id, "ANEWS_NO_HOSTAGE");
        return HAM_SUPERCEDE;
    }
    return HAM_IGNORED;
}

/**
 * The knife slot holds the camera: the knife must never hit anybody.
 */
public Fwd_BlockKnifeAttack(ent) {
    new id = pev(ent, pev_owner);
    return (is_user_alive(id) && g_IsJournalist[id]) ? HAM_SUPERCEDE : HAM_IGNORED;
}

/**
 * Keeps the reporter on the camera (knife) or the P228. Any other weapon
 * triggers a re-equip. Also hides the knife view model while filming.
 */
public Event_CurWeapon(id) {
    if (!is_user_alive(id) || !g_IsJournalist[id]) return;

    new weaponID = read_data(2);
    if (weaponID != CSW_KNIFE && weaponID != CSW_P228) {
        ScheduleEquip(id, 0.05);
        return;
    }

    if (weaponID == CSW_KNIFE) {
        set_pev(id, pev_weaponmodel2, MODEL_CAM_P);
        if (g_IsFilming[id]) set_pev(id, pev_viewmodel2, "");
    } else if (g_IsFilming[id]) {
        // Switching to the pistol stops the recording.
        g_IsFilming[id] = false;
        StopFilmingView(id);
    }
}

/**
 * A reporter who (re)spawns gets equipped again.
 */
public Fwd_PlayerSpawn_Post(id) {
    if (g_ModActive && is_user_alive(id) && g_IsJournalist[id]) {
        g_IsFilming[id] = false;
        ScheduleEquip(id, 0.1);
    }
}

/**
 * Runs every frame for every player: right click toggles the camera and
 * the reporter speed depends on the recording state.
 */
public Fwd_PlayerPreThink(id) {
    if (!is_user_alive(id) || !g_IsJournalist[id]) return;

    new buttons = pev(id, pev_button), oldbuttons = pev(id, pev_oldbuttons);

    if ((buttons & IN_ATTACK2) && !(oldbuttons & IN_ATTACK2)) {
        if (get_user_weapon(id) == CSW_KNIFE) {
            g_IsFilming[id] = !g_IsFilming[id];
            if (g_IsFilming[id]) StartFilmingView(id);
            else StopFilmingView(id);
        } else if (!is_user_bot(id)) {
            client_print(id, print_center, "%L", id, "ANEWS_SWITCH_CAM");
        }
    }
    set_user_maxspeed(id, g_IsFilming[id] ? SPEED_FILMING : SPEED_NORMAL);
}

/* =====================================================================
 *  CAMERA VIEW AND EFFECTS
 * =================================================================== */

/**
 * REC on: first person, optical zoom (FOV 55), green VHS filter, beep.
 */
StartFilmingView(id) {
    if (is_user_bot(id)) return;

    client_cmd(id, "spk buttons/blip1");
    set_view(id, CAMERA_NONE);
    if (get_user_weapon(id) == CSW_KNIFE) set_pev(id, pev_viewmodel2, "");

    message_begin(MSG_ONE, g_MsgSetFOV, _, id);
    write_byte(55);
    message_end();

    message_begin(MSG_ONE, g_MsgScreenFade, _, id);
    write_short(1<<12); write_short(1<<12); write_short(0x0004);
    write_byte(15); write_byte(85); write_byte(25); write_byte(75);
    message_end();
}

/**
 * REC off: back to third person and normal vision.
 */
StopFilmingView(id) {
    if (!is_user_connected(id) || is_user_bot(id)) return;

    set_view(id, (is_user_alive(id) && g_IsJournalist[id]) ? CAMERA_3RDPERSON : CAMERA_NONE);
    client_cmd(id, "spk weapons/dryfire_pistol");
    ResetVisualEffectsOnly(id);
}

/**
 * Removes the zoom and the screen filter (FOV 90, no fade).
 */
ResetVisualEffectsOnly(id) {
    if (!is_user_connected(id) || is_user_bot(id)) return;

    message_begin(MSG_ONE, g_MsgSetFOV, _, id);
    write_byte(90);
    message_end();

    message_begin(MSG_ONE, g_MsgScreenFade, _, id);
    write_short(1<<10); write_short(1<<10); write_short(0x0000);
    write_byte(0); write_byte(0); write_byte(0); write_byte(0);
    message_end();
}

/**
 * Repeating HUD of the reporters (REC banner or help line).
 * Stays silent once the round is over so it never covers the recap.
 */
public Task_CameraHUD() {
    if (!g_ModActive || g_RoundOver) return;

    for (new id = 1; id <= g_MaxPlayers; id++) {
        if (!is_user_alive(id) || !g_IsJournalist[id] || is_user_bot(id)) continue;

        if (g_IsFilming[id]) {
            set_hudmessage(255, 30, 30, -1.0, 0.10, 1, 0.0, 0.5, 0.0, 0.0, 1);
            show_hudmessage(id, "%L", id, "ANEWS_HUD_REC", g_TeamAudimat[TEAM_T], g_TeamAudimat[TEAM_CT]);

            // An enemy kept in the frame for ~1.2 s (3 ticks) gives points.
            if (IsSeeingAnyEnemy(id)) {
                if (++g_EnemyFilmTicks[id] >= 3) {
                    g_EnemyFilmTicks[id] = 0;
                    ShowScoreAlert(id, 2, "ANEWS_R_ENEMY", false);
                }
            } else {
                g_EnemyFilmTicks[id] = 0;
            }
        } else {
            g_EnemyFilmTicks[id] = 0;
            set_hudmessage(200, 200, 200, -1.0, 0.88, 0, 0.0, 0.5, 0.0, 0.0, 1);
            show_hudmessage(id, "%L", id, "ANEWS_HUD_IDLE", g_TeamAudimat[TEAM_T], g_TeamAudimat[TEAM_CT]);
        }
    }
}

/* =====================================================================
 *  SCORING (RATINGS)
 * =================================================================== */

/**
 * Adds ratings points to a reporter (and to his team) and shows the
 * "+X PTS" alert on his screen.
 *
 * @param id          reporter who scores
 * @param pts         points to add
 * @param reasonKey   language key of the reason text
 * @param isJackpot   true = plays the Breaking News jingle
 */
ShowScoreAlert(id, pts, const reasonKey[], bool:isJackpot) {
    // Nothing counts (or displays) once the round recap is out.
    if (!g_ModActive || g_RoundOver) return;

    g_Audimat[id] += pts;
    new team = get_user_team(id);
    if (team == TEAM_T || team == TEAM_CT) g_TeamAudimat[team] += pts;

    if (is_user_bot(id)) return;

    client_cmd(id, isJackpot ? "spk alerte_news/breaking_news" : "spk buttons/bell1");

    set_hudmessage(255, 220, 0, -1.0, 0.30, 1, 0.1, 2.0, 0.1, 0.2, 2);
    show_hudmessage(id, "%L^n%L", id, "ANEWS_SCORE_PTS", pts, id, reasonKey);
}

/**
 * Kill / headshot / duel scoring, plus the final duel bonus and the
 * survivors check.
 */
public Event_DeathMsg() {
    if (!g_ModActive) return;

    new killer = read_data(1), victim = read_data(2), headshot = read_data(3);

    // A dying reporter loses the camera effects immediately.
    if (is_user_connected(victim) && g_IsJournalist[victim]) {
        g_IsFilming[victim] = false;
        if (!is_user_bot(victim)) set_view(victim, CAMERA_NONE);
        ResetVisualEffectsOnly(victim);
    }

    // Every filming reporter (except the actors) may score the kill.
    if (is_user_connected(victim)) {
        for (new id = 1; id <= g_MaxPlayers; id++) {
            if (!is_user_alive(id) || !g_IsJournalist[id] || !g_IsFilming[id]) continue;
            if (id == killer || id == victim) continue;

            new bool:seeVictim = IsEntityInCamera(id, victim);
            new bool:seeKiller = (is_user_alive(killer) && IsEntityInCamera(id, killer));

            if (seeVictim && seeKiller) {
                if (headshot) ShowScoreAlert(id, 30, "ANEWS_R_DUEL_HS", false);
                else ShowScoreAlert(id, 25, "ANEWS_R_DUEL", false);
            } else if (seeVictim || seeKiller) {
                if (headshot) ShowScoreAlert(id, 15, "ANEWS_R_KILL_HS", false);
                else ShowScoreAlert(id, 10, "ANEWS_R_KILL", false);
            }
        }
    }

    // Final duel: the reporter who kills the other one wins a bonus.
    if (g_FinalDuel && killer != victim
        && killer >= 1 && killer <= g_MaxPlayers && g_IsJournalist[killer]
        && victim >= 1 && victim <= g_MaxPlayers && g_IsJournalist[victim]) {
        ShowScoreAlert(killer, BONUS_DUELWIN, "ANEWS_R_DUELWIN", true);
    }

    CheckSurvivors(victim);
}

/**
 * Objective events (bomb plant / defuse, hostage rescue).
 * The actor must be in the camera of a filming reporter.
 *
 * @param pts         points awarded
 * @param reasonKey   language key of the reason text
 * @param isJackpot   true = plays the Breaking News jingle
 */
CheckObjectiveEvent(pts, const reasonKey[], bool:isJackpot) {
    if (!g_ModActive) return;

    new loguser[80], name[32];
    read_logargv(0, loguser, charsmax(loguser));
    parse_loguser(loguser, name, charsmax(name));

    new actor = get_user_index(name);
    if (!is_user_alive(actor)) return;

    for (new id = 1; id <= g_MaxPlayers; id++) {
        if (is_user_alive(id) && g_IsJournalist[id] && g_IsFilming[id] && IsEntityInCamera(id, actor)) {
            ShowScoreAlert(id, pts, reasonKey, isJackpot);
        }
    }
}

public Event_BombPlanted()     { CheckObjectiveEvent(30, "ANEWS_R_PLANT", true); }
public Event_BombDefused()     { CheckObjectiveEvent(35, "ANEWS_R_DEFUSE", true); }
public Event_HostageRescued()  { CheckObjectiveEvent(25, "ANEWS_R_HOSTAGE", false); }

/**
 * Bomb explosion: finds the C4 entity and rewards every reporter who
 * is filming the explosion point. Debug lines are written in the AMXX
 * log when alerte_news_debug is 1, to help testing this rare event.
 */
public Event_BombExploded() {
    if (!g_ModActive) return;

    new bool:dbg = (get_pcvar_num(g_pcvDebug) != 0);
    new bool:found = false;
    new c4 = engfunc(EngFunc_FindEntityByString, -1, "classname", "grenade");

    while (c4 > 0) {
        new model[32];
        pev(c4, pev_model, model, charsmax(model));

        if (containi(model, "c4") != -1) {
            found = true;

            new Float:c4Origin[3];
            pev(c4, pev_origin, c4Origin);
            c4Origin[2] += 45.0;   // aim a bit above the ground

            for (new id = 1; id <= g_MaxPlayers; id++) {
                if (is_user_alive(id) && g_IsJournalist[id] && g_IsFilming[id] && IsPointInCamera(id, c4Origin)) {
                    ShowScoreAlert(id, 50, "ANEWS_R_EXPLODE", true);
                    if (dbg) log_amx("[debug] explosion filmed by player %d", id);
                }
            }
            break;
        }
        c4 = engfunc(EngFunc_FindEntityByString, c4, "classname", "grenade");
    }

    if (dbg) {
        if (found) log_amx("[debug] Target_Bombed: C4 entity found.");
        else log_amx("[debug] Target_Bombed: C4 entity NOT found (already removed?).");
    }
}

/* =====================================================================
 *  SURVIVORS CHECK AND FINAL DUEL
 * =================================================================== */

/**
 * Looks at who is still alive (the just-killed victim is ignored, as his
 * "alive" flag may not be updated yet) and applies two rules:
 *
 *  A) A team has no soldier left but the enemy has: its reporter is
 *     eliminated so that the round can end.
 *  B) Both teams have no soldier left and both reporters are alive:
 *     the FINAL DUEL starts.
 *
 * @param victim   player who just died (0 = none)
 */
CheckSurvivors(victim) {
    if (!g_ModActive || g_RoundOver || g_FinalDuel) return;

    new soldiers[3], reporters[3], reporterId[3];

    for (new id = 1; id <= g_MaxPlayers; id++) {
        if (id == victim || !is_user_alive(id)) continue;

        new team = get_user_team(id);
        if (team != TEAM_T && team != TEAM_CT) continue;

        if (g_IsJournalist[id]) {
            reporters[team]++;
            reporterId[team] = id;
        } else {
            soldiers[team]++;
        }
    }

    // Rule A
    for (new team = TEAM_T; team <= TEAM_CT; team++) {
        new enemy = (team == TEAM_T) ? TEAM_CT : TEAM_T;

        if (soldiers[team] == 0 && reporters[team] > 0 && soldiers[enemy] > 0) {
            SilentKillReporter(reporterId[team]);
        }
    }

    // Rule B
    if (soldiers[TEAM_T] == 0 && soldiers[TEAM_CT] == 0
        && reporters[TEAM_T] > 0 && reporters[TEAM_CT] > 0) {
        StartFinalDuel(reporterId[TEAM_T], reporterId[TEAM_CT]);
    }
}

/**
 * Eliminates a reporter without a kill message (no frag for anybody).
 */
SilentKillReporter(id) {
    if (!is_user_alive(id)) return;

    g_IsFilming[id] = false;
    if (!is_user_bot(id)) set_view(id, CAMERA_NONE);
    ResetVisualEffectsOnly(id);
    user_silentkill(id);
}

/**
 * Starts the final duel: full ammo for both reporters and a countdown.
 * Reporters cannot pick up weapons, so they get their P228 refilled.
 */
StartFinalDuel(repT, repCT) {
    g_FinalDuel = true;
    g_DuelTimeLeft = clamp(get_pcvar_num(g_pcvDuelTime), 10, 120);

    RefillP228(repT);
    RefillP228(repCT);

    client_cmd(0, "spk buttons/bell1");
    set_task(1.0, "Task_DuelTick", TASK_DUEL, _, _, "b");

    if (get_pcvar_num(g_pcvDebug)) log_amx("[debug] Final duel started (%d s).", g_DuelTimeLeft);
}

/**
 * Stops the duel countdown (round over or duel resolved).
 */
StopFinalDuel() {
    g_FinalDuel = false;
    remove_task(TASK_DUEL);
}

/**
 * Fills the P228 magazine and the backpack ammo of a reporter.
 */
RefillP228(id) {
    if (!is_user_alive(id)) return;

    cs_set_user_bpammo(id, CSW_P228, P228_MAX_BPAMMO);

    new weapon = find_ent_by_owner(-1, "weapon_p228", id);
    if (weapon > 0) cs_set_weapon_ammo(weapon, P228_CLIP);
}

/**
 * One tick per second during the final duel:
 *  - keeps the ammo full and shows the countdown to everybody
 *  - when time is up, the reporter with the best ratings survives
 *    (a tie eliminates both reporters: draw round)
 */
public Task_DuelTick() {
    new repT = g_TeamReporter[TEAM_T], repCT = g_TeamReporter[TEAM_CT];

    if (!g_FinalDuel || g_RoundOver || !IsLiveReporter(repT) || !IsLiveReporter(repCT)) {
        StopFinalDuel();
        return;
    }

    if (g_DuelTimeLeft > 0) {
        RefillP228(repT);
        RefillP228(repCT);
        ShowDuelHud(g_DuelTimeLeft);
        g_DuelTimeLeft--;
        return;
    }

    // --- Time is up ---
    new scoreT = g_TeamAudimat[TEAM_T], scoreCT = g_TeamAudimat[TEAM_CT];

    for (new id = 1; id <= g_MaxPlayers; id++) {
        if (!is_user_connected(id) || is_user_bot(id)) continue;
        client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_DUEL_TIMEOUT");
    }

    if (scoreT > scoreCT)       SilentKillReporter(repCT);
    else if (scoreCT > scoreT)  SilentKillReporter(repT);
    else {
        SilentKillReporter(repT);
        SilentKillReporter(repCT);
    }
    StopFinalDuel();
}

/**
 * Shows the duel countdown to every human player (HUD channel 4).
 */
ShowDuelHud(secondsLeft) {
    for (new id = 1; id <= g_MaxPlayers; id++) {
        if (!is_user_connected(id) || is_user_bot(id)) continue;

        set_hudmessage(255, 60, 60, -1.0, 0.17, 0, 0.0, 1.1, 0.0, 0.0, 4);
        show_hudmessage(id, "%L", id, "ANEWS_DUEL_HUD", secondsLeft);
    }
}

/**
 * @return  true if the id is a living reporter.
 */
bool:IsLiveReporter(id) {
    return (id >= 1 && id <= g_MaxPlayers && is_user_alive(id) && g_IsJournalist[id]);
}

/* =====================================================================
 *  CAMERA GEOMETRY
 * =================================================================== */

/**
 * @return  true if any living enemy of the reporter is in his camera.
 */
bool:IsSeeingAnyEnemy(journalist) {
    new myTeam = get_user_team(journalist);

    for (new target = 1; target <= g_MaxPlayers; target++) {
        if (target != journalist && is_user_alive(target)
            && get_user_team(target) != myTeam && IsEntityInCamera(journalist, target)) {
            return true;
        }
    }
    return false;
}

/**
 * @return  true if the entity origin is inside the observer's camera.
 */
bool:IsEntityInCamera(observer, target) {
    new Float:targetOrigin[3];
    pev(target, pev_origin, targetOrigin);
    return IsPointInCamera(observer, targetOrigin);
}

/**
 * A point is "in the camera" when it is:
 *  - closer than CAM_MAX_DIST,
 *  - inside the view cone (dot product >= CAM_MIN_DOT),
 *  - not hidden behind a wall (a trace line reaches it, players ignored).
 */
bool:IsPointInCamera(observer, Float:targetOrigin[3]) {
    new Float:obsOrigin[3], Float:obsViewOfs[3];
    pev(observer, pev_origin, obsOrigin);
    pev(observer, pev_view_ofs, obsViewOfs);
    obsOrigin[0] += obsViewOfs[0];
    obsOrigin[1] += obsViewOfs[1];
    obsOrigin[2] += obsViewOfs[2];

    new Float:vAngles[3], Float:vForward[3], Float:vToTarget[3];
    pev(observer, pev_v_angle, vAngles);
    engfunc(EngFunc_MakeVectors, vAngles);
    global_get(glb_v_forward, vForward);

    vToTarget[0] = targetOrigin[0] - obsOrigin[0];
    vToTarget[1] = targetOrigin[1] - obsOrigin[1];
    vToTarget[2] = targetOrigin[2] - obsOrigin[2];

    new Float:len = floatsqroot(vToTarget[0]*vToTarget[0] + vToTarget[1]*vToTarget[1] + vToTarget[2]*vToTarget[2]);
    if (len == 0.0 || len > CAM_MAX_DIST) return false;

    vToTarget[0] /= len;
    vToTarget[1] /= len;
    vToTarget[2] /= len;

    if ((vForward[0]*vToTarget[0] + vForward[1]*vToTarget[1] + vForward[2]*vToTarget[2]) < CAM_MIN_DOT) {
        return false;
    }

    new tr = create_tr2();
    engfunc(EngFunc_TraceLine, obsOrigin, targetOrigin, IGNORE_MONSTERS, observer, tr);
    new Float:fraction;
    get_tr2(tr, TR_flFraction, fraction);
    free_tr2(tr);

    return (fraction == 1.0);
}

/* =====================================================================
 *  IN-GAME MENU  (/journaliste)
 * =================================================================== */

/**
 * Chat / console command: opens the main menu.
 */
public Cmd_Menu(id) {
    ShowMainMenu(id);
    return PLUGIN_HANDLED;     // hide the command from the public chat
}

/**
 * @return  true if the player may change the mod settings:
 *          admins with the CFG flag ("i"), or the host of a listen server.
 */
bool:CanManageMod(id) {
    if (get_user_flags(id) & ADMIN_CFG) return true;
    if (!is_dedicated_server() && id == 1) return true;
    return false;
}

/**
 * @return  true if the player's language is the given 2-letter code.
 */
bool:PlayerLangIs(id, const code[]) {
    new lang[8];
    get_user_info(id, "lang", lang, charsmax(lang));
    if (!lang[0]) get_cvar_string("amx_language", lang, charsmax(lang));
    return bool:equali(lang, code);
}

/**
 * Builds and displays the menu (rebuilt each time to show current state).
 *   1. Francais     2. English     3. Mod ON/OFF (admin)     4. Help
 */
ShowMainMenu(id) {
    new text[128], title[64], stateText[32], pending[32], adminTag[32];

    formatex(title, charsmax(title), "\y%L", id, "ANEWS_MENU_TITLE");
    new menu = menu_create(title, "Menu_Handler");
    new callback = menu_makecallback("Menu_ItemCallback");

    // 1 - French
    formatex(text, charsmax(text), "%s Francais", PlayerLangIs(id, "fr") ? "\y[x]\w" : "\d[ ]\w");
    menu_additem(menu, text, "", 0, callback);

    // 2 - English
    formatex(text, charsmax(text), "%s English", PlayerLangIs(id, "en") ? "\y[x]\w" : "\d[ ]\w");
    menu_additem(menu, text, "", 0, callback);

    // 3 - Enable / disable the mod
    new bool:cfgOn = (get_pcvar_num(g_pcvEnable) != 0);
    formatex(stateText, charsmax(stateText), "%L", id, cfgOn ? "ANEWS_STATE_ON" : "ANEWS_STATE_OFF");
    if (cfgOn != g_ModActive) formatex(pending, charsmax(pending), " %L", id, "ANEWS_STATE_PENDING");
    if (!CanManageMod(id)) formatex(adminTag, charsmax(adminTag), " %L", id, "ANEWS_MENU_ADMIN");

    formatex(text, charsmax(text), "%L%s", id, "ANEWS_MENU_TOGGLE", stateText, pending, adminTag);
    menu_additem(menu, text, "", 0, callback);

    // 4 - Help
    formatex(text, charsmax(text), "%L", id, "ANEWS_MENU_HELP");
    menu_additem(menu, text, "", 0, callback);

    formatex(text, charsmax(text), "%L", id, "ANEWS_MENU_EXIT");
    menu_setprop(menu, MPROP_EXITNAME, text);

    menu_display(id, menu, 0);
}

/**
 * Greys out the "enable / disable" entry for non-admin players.
 */
public Menu_ItemCallback(id, menu, item) {
    if (item == 2 && !CanManageMod(id)) return ITEM_DISABLED;
    return ITEM_ENABLED;
}

/**
 * Handles the menu selection.
 */
public Menu_Handler(id, menu, item) {
    menu_destroy(menu);
    if (item == MENU_EXIT) return PLUGIN_HANDLED;

    switch (item) {
        case 0: { SetPlayerLanguage(id, "fr"); ShowMainMenu(id); }
        case 1: { SetPlayerLanguage(id, "en"); ShowMainMenu(id); }
        case 2: {
            if (CanManageMod(id)) ToggleMod(id);
            else client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_NOT_ADMIN");
            ShowMainMenu(id);
        }
        case 3: { ShowHelp(id); ShowMainMenu(id); }
    }
    return PLUGIN_HANDLED;
}

/**
 * Stores the language of a player. The "lang" info is what AMX Mod X reads
 * for %L. It is also saved on the client (setinfo) so that it is
 * remembered on the next connection.
 */
SetPlayerLanguage(id, const code[]) {
    set_user_info(id, "lang", code);
    client_cmd(id, "setinfo lang %s", code);

    client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_LANG_SET");
}

/**
 * Switches the mod on/off. The change is applied at the next round.
 */
ToggleMod(id) {
    new bool:newState = (get_pcvar_num(g_pcvEnable) == 0);
    set_pcvar_num(g_pcvEnable, newState ? 1 : 0);

    new name[32];
    get_user_name(id, name, charsmax(name));
    log_amx("%s %s Alerte News (applied at next round).", name, newState ? "enabled" : "disabled");

    for (new i = 1; i <= g_MaxPlayers; i++) {
        if (!is_user_connected(i) || is_user_bot(i)) continue;

        client_print_color(i, print_team_default, "^4[%L]^1 %L", i, "ANEWS_PREFIX",
            i, newState ? "ANEWS_TOGGLED_ON" : "ANEWS_TOGGLED_OFF", name);
    }
}

/**
 * Prints the short "how to play" in the player's chat.
 */
ShowHelp(id) {
    client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_HELP_1");
    client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_HELP_2");
    client_print_color(id, print_team_default, "^4[%L]^1 %L", id, "ANEWS_PREFIX", id, "ANEWS_HELP_3");
}
