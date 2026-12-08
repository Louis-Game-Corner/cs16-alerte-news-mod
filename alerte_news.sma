#include <amxmodx>
#include <engine>
#include <fun>
#include <fakemeta>
#include <hamsandwich>
#pragma tabsize 0

#define PLUGIN "Alerte News - Duel Mediatique"
#define VERSION "1.0"
#define AUTHOR "LouisGameCorner"

new bool:g_IsJournalist[33], bool:g_IsFilming[33];
new g_TimesJournalist[33], g_Audimat[33], g_EnemyFilmTicks[33];
new g_TeamReporter[3], g_TeamAudimat[3];
new g_MsgSetFOV, g_MsgScreenFade;

new const MODEL_VIP[] = "models/player/vip/vip.mdl";
new const MODEL_CAM_P[] = "models/p_tripmine.mdl";

new const g_BlockedBuyCmds[][] = {
    "buy", "buyammo1", "buyammo2", "buyequip", "cl_autobuy", "cl_rebuy",
    "glock", "usp", "p228", "deagle", "elites", "fn57",
    "m3", "xm1014", "mac10", "tmp", "mp5", "ump45", "p90",
    "galil", "ak47", "scout", "sg552", "awp", "g3sg1",
    "famas", "m4a1", "aug", "sg550", "m249",
    "primammo", "secammo", "vest", "vesthelm", "flash", "hegren", "sgren", "nvgs", "defuser", "shield"
};

public plugin_precache() {
    precache_model(MODEL_VIP);
    precache_model(MODEL_CAM_P);
    precache_model("models/rpgrocket.mdl");
    precache_sound("buttons/blip1.wav");
    precache_sound("weapons/dryfire_pistol.wav");
    precache_sound("buttons/bell1.wav");
    precache_sound("buttons/button9.wav");
    precache_sound("alerte_news/role_reporter.wav");
    precache_sound("alerte_news/breaking_news.wav");
}

public plugin_init() {
    register_plugin(PLUGIN, VERSION, AUTHOR);
    for (new i = 0; i != sizeof(g_BlockedBuyCmds); i++) register_clcmd(g_BlockedBuyCmds[i], "Cmd_BlockBuy");
    register_clcmd("menuselect", "Cmd_BlockMenuBuy");

    RegisterHam(Ham_Spawn, "player", "Fwd_PlayerSpawn_Post", 1);
    RegisterHam(Ham_Player_PreThink, "player", "Fwd_PlayerPreThink");
    RegisterHam(Ham_Touch, "weaponbox", "Fwd_WeaponTouch");
    RegisterHam(Ham_Touch, "armoury_entity", "Fwd_WeaponTouch");
    RegisterHam(Ham_Weapon_PrimaryAttack, "weapon_knife", "Fwd_BlockKnifeAttack");
    RegisterHam(Ham_Weapon_SecondaryAttack, "weapon_knife", "Fwd_BlockKnifeAttack");

    register_forward(FM_SetClientKeyValue, "Fwd_SetClientKeyValue");
    register_event("DeathMsg", "Event_DeathMsg", "a");
    register_event("CurWeapon", "Event_CurWeapon", "be", "1=1");
    register_event("HLTV", "Event_NewRound", "a", "1=0", "2=0");

    register_logevent("Event_RoundEnd", 2, "1=Round_End");
    register_logevent("Event_BombPlanted", 3, "2=Planted_The_Bomb");
    register_logevent("Event_BombDefused", 3, "2=Defused_The_Bomb");
    register_logevent("Event_BombExploded", 6, "3=Target_Bombed");
    register_logevent("Event_HostageRescued", 3, "2=Rescued_A_Hostage");

    g_MsgSetFOV = get_user_msgid("SetFOV");
    g_MsgScreenFade = get_user_msgid("ScreenFade");
    set_task(0.4, "Task_CameraHUD", 1000, _, _, "b");
}

public Fwd_SetClientKeyValue(id, const infobuffer[], const key[], const value[]) {
    if (is_user_connected(id) && g_IsJournalist[id] && equal(key, "model") && !equal(value, "vip")) {
        set_user_info(id, "model", "vip");
        return FMRES_SUPERCEDE;
    }
    return FMRES_IGNORED;
}

public client_connect(id) {
    g_IsJournalist[id] = false; g_IsFilming[id] = false;
    g_TimesJournalist[id] = 0; g_Audimat[id] = 0; g_EnemyFilmTicks[id] = 0;
}

public client_disconnect(id) {
    if (g_TeamReporter[1] == id) g_TeamReporter[1] = 0;
    if (g_TeamReporter[2] == id) g_TeamReporter[2] = 0;
    g_IsJournalist[id] = false;
}

public Event_NewRound() {
    g_TeamAudimat[1] = 0; g_TeamAudimat[2] = 0;
    g_TeamReporter[1] = 0; g_TeamReporter[2] = 0;
    for (new id = 1; id <= 32; id++) {
        g_IsJournalist[id] = false; g_IsFilming[id] = false;
        g_Audimat[id] = 0; g_EnemyFilmTicks[id] = 0;
        if (is_user_connected(id)) {
            ResetToNormalSoldier(id);
        }
    }
    set_task(0.3, "Task_AssignReporters");
}

ResetToNormalSoldier(id) {
    if (!is_user_bot(id)) set_view(id, CAMERA_NONE);
    ResetVisualEffectsOnly(id);
    new team = get_user_team(id);
    if (team == 1) set_user_info(id, "model", "terror");
    else if (team == 2) set_user_info(id, "model", "urban");
}

public Task_AssignReporters() {
    AssignReporterForTeam(1, "TERRORIST");
    AssignReporterForTeam(2, "CT");
}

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

    if (bestCandidate > 0) {
        g_IsJournalist[bestCandidate] = true;
        g_TimesJournalist[bestCandidate]++;
        g_TeamReporter[teamIdx] = bestCandidate;
        if (!is_user_bot(bestCandidate)) {
            client_cmd(bestCandidate, "spk alerte_news/role_reporter");
            set_hudmessage(255, 220, 0, -1.0, 0.22, 1, 0.1, 4.0, 0.1, 0.2, 2);
            show_hudmessage(bestCandidate, "TU ES LE REPORTER ALERTE NEWS DE TON EQUIPE !^nSlot 3 : Camera (Clic droit) | Slot 2 : P228");
            client_print(bestCandidate, print_chat, "[ALERTE NEWS] Tu es Reporter ! Vue 3e personne activee hors tournage.");
        }
        EquipJournalist(bestCandidate);
    }
}
public Event_RoundEnd() {
    new nameT[32] = "Aucun", nameCT[32] = "Aucun";
    new repT = g_TeamReporter[1], repCT = g_TeamReporter[2];

    if (is_user_connected(repT)) {
        get_user_name(repT, nameT, charsmax(nameT));
        if (is_user_alive(repT)) { g_Audimat[repT] += 15; g_TeamAudimat[1] += 15; }
        g_IsFilming[repT] = false; ResetVisualEffectsOnly(repT);
    }
    if (is_user_connected(repCT)) {
        get_user_name(repCT, nameCT, charsmax(nameCT));
        if (is_user_alive(repCT)) { g_Audimat[repCT] += 15; g_TeamAudimat[2] += 15; }
        g_IsFilming[repCT] = false; ResetVisualEffectsOnly(repCT);
    }

    new headline[96];
    new bestScore = (g_TeamAudimat[1] > g_TeamAudimat[2]) ? g_TeamAudimat[1] : g_TeamAudimat[2];
    if (bestScore == 0) copy(headline, charsmax(headline), "ECRAN NOIR : Aucun reporter n'a ramene d'images !");
    else if (g_TeamAudimat[1] > g_TeamAudimat[2]) formatex(headline, charsmax(headline), "FLASH SPECIAL : %s (TERRO) rafle l'audimat !", nameT);
    else if (g_TeamAudimat[2] > g_TeamAudimat[1]) formatex(headline, charsmax(headline), "FLASH SPECIAL : %s (COUNTER) rafle l'audimat !", nameCT);
    else copy(headline, charsmax(headline), "EGALITE PARFAITE ENTRE LES DEUX CHAINES D'INFO !");

    set_hudmessage(255, 40, 40, -1.0, 0.25, 1, 0.2, 5.5, 0.2, 0.5, 3);
    client_cmd(0, "spk buttons/button9");
    show_hudmessage(0, "=== [ ALERTE NEWS - FLASH INFO ] ===^n%s^n^nTerro (%s) : %d pts  |  Counter (%s) : %d pts", headline, nameT, g_TeamAudimat[1], nameCT, g_TeamAudimat[2]);
}

public Cmd_BlockBuy(id) {
    if (is_user_alive(id) && g_IsJournalist[id]) { client_print(id, print_center, "Achat interdit pour la Presse !"); return PLUGIN_HANDLED; }
    return PLUGIN_CONTINUE;
}

public Cmd_BlockMenuBuy(id) {
    if (is_user_alive(id) && g_IsJournalist[id]) {
        new arg[4]; read_argv(1, arg, charsmax(arg));
        new key = str_to_num(arg);
        if (key >= 1 && key <= 8) {
            new menu, newmenu; player_menu_info(id, menu, newmenu);
            if (menu == 0 && newmenu == -1) return PLUGIN_HANDLED;
        }
    }
    return PLUGIN_CONTINUE;
}

public Fwd_BlockKnifeAttack(ent) {
    new id = pev(ent, pev_owner);
    return (is_user_alive(id) && g_IsJournalist[id]) ? HAM_SUPERCEDE : HAM_IGNORED;
}

public Event_CurWeapon(id) {
    if (!is_user_alive(id) || !g_IsJournalist[id]) return;
    new weaponID = read_data(2);
    if (weaponID != CSW_KNIFE && weaponID != CSW_P228) { set_task(0.05, "EquipJournalist", id); return; }

    if (weaponID == CSW_KNIFE) {
        set_pev(id, pev_weaponmodel2, MODEL_CAM_P);
        if (g_IsFilming[id]) set_pev(id, pev_viewmodel2, "");
    } else if (g_IsFilming[id]) {
        g_IsFilming[id] = false; StopFilmingView(id);
    }
}

public Fwd_PlayerSpawn_Post(id) {
    if (is_user_alive(id) && g_IsJournalist[id]) { g_IsFilming[id] = false; set_task(0.1, "EquipJournalist", id); }
}

public EquipJournalist(id) {
    if (!is_user_alive(id) || !g_IsJournalist[id]) return;
    if (user_has_weapon(id, 6)) engclient_cmd(id, "drop", "weapon_c4");

    strip_user_weapons(id);
    give_item(id, "weapon_knife");
    give_item(id, "weapon_p228");
    give_item(id, "item_assaultsuit");
    set_user_armor(id, 100);
    set_user_info(id, "model", "vip");

    if (get_user_weapon(id) == CSW_KNIFE) set_pev(id, pev_weaponmodel2, MODEL_CAM_P);
    StopFilmingView(id);
}

public Fwd_WeaponTouch(ent, id) { return (is_user_alive(id) && g_IsJournalist[id]) ? HAM_SUPERCEDE : HAM_IGNORED; }

public Fwd_PlayerPreThink(id) {
    if (!is_user_alive(id) || !g_IsJournalist[id]) return;
    new buttons = pev(id, pev_button), oldbuttons = pev(id, pev_oldbuttons);
    if ((buttons & IN_ATTACK2) && !(oldbuttons & IN_ATTACK2)) {
        if (get_user_weapon(id) == CSW_KNIFE) {
            g_IsFilming[id] = !g_IsFilming[id];
            if (g_IsFilming[id]) StartFilmingView(id);
            else StopFilmingView(id);
        } else if (!is_user_bot(id)) client_print(id, print_center, "Passe sur le Slot 3 (Camera) pour filmer !");
    }
    set_user_maxspeed(id, g_IsFilming[id] ? 185.0 : 275.0);
}

StartFilmingView(id) {
    if (is_user_bot(id)) return;
    client_cmd(id, "spk buttons/blip1");
    set_view(id, CAMERA_NONE);
    if (get_user_weapon(id) == CSW_KNIFE) set_pev(id, pev_viewmodel2, "");
    message_begin(MSG_ONE, g_MsgSetFOV, _, id); write_byte(55); message_end();
    message_begin(MSG_ONE, g_MsgScreenFade, _, id);
    write_short(1<<12); write_short(1<<12); write_short(0x0004);
    write_byte(15); write_byte(85); write_byte(25); write_byte(75); message_end();
}

StopFilmingView(id) {
    if (!is_user_connected(id) || is_user_bot(id)) return;
    set_view(id, (is_user_alive(id) && g_IsJournalist[id]) ? CAMERA_3RDPERSON : CAMERA_NONE);
    client_cmd(id, "spk weapons/dryfire_pistol");
    ResetVisualEffectsOnly(id);
}

ResetVisualEffectsOnly(id) {
    if (!is_user_connected(id) || is_user_bot(id)) return;
    message_begin(MSG_ONE, g_MsgSetFOV, _, id); write_byte(90); message_end();
    message_begin(MSG_ONE, g_MsgScreenFade, _, id);
    write_short(1<<10); write_short(1<<10); write_short(0x0000);
    write_byte(0); write_byte(0); write_byte(0); write_byte(0); message_end();
}

public Task_CameraHUD() {
    for (new id = 1; id <= 32; id++) {
        if (!is_user_alive(id) || !g_IsJournalist[id] || is_user_bot(id)) continue;
        if (g_IsFilming[id]) {
            set_hudmessage(255, 30, 30, -1.0, 0.10, 1, 0.0, 0.5, 0.0, 0.0, 1);
            show_hudmessage(id, "[ O REC ] ALERTE NEWS - EN DIRECT^nAudimat Terro : %d pts  |  Audimat Counter : %d pts", g_TeamAudimat[1], g_TeamAudimat[2]);
            if (IsSeeingAnyEnemy(id)) {
                if (++g_EnemyFilmTicks[id] >= 3) { g_EnemyFilmTicks[id] = 0; ShowScoreAlert(id, 2, "ENNEMI CADRE EN DIRECT !", false); }
            } else g_EnemyFilmTicks[id] = 0;
        } else {
            g_EnemyFilmTicks[id] = 0;
            set_hudmessage(200, 200, 200, -1.0, 0.88, 0, 0.0, 0.5, 0.0, 0.0, 1);
            show_hudmessage(id, "Vue 3e Personne | Slot 3: Filmer (Clic droit) | Slot 2: P228 | T: %d | CT: %d", g_TeamAudimat[1], g_TeamAudimat[2]);
        }
    }
}

bool:IsSeeingAnyEnemy(journalist) {
    new myTeam = get_user_team(journalist);
    for (new target = 1; target <= 32; target++) {
        if (target != journalist && is_user_alive(target) && get_user_team(target) != myTeam && IsEntityInCamera(journalist, target)) return true;
    }
    return false;
}

ShowScoreAlert(id, pts, const reason[], bool:isBombJackpot) {
    g_Audimat[id] += pts;
    new team = get_user_team(id);
    if (team == 1 || team == 2) g_TeamAudimat[team] += pts;
    if (!is_user_bot(id)) {
        if (isBombJackpot) {
            client_cmd(id, "spk alerte_news/breaking_news");
        } else {
            client_cmd(id, "spk buttons/bell1");
        }
        set_hudmessage(255, 220, 0, -1.0, 0.28, 1, 0.1, 2.0, 0.1, 0.2, 2);
        show_hudmessage(id, "+%d PTS D'AUDIMAT !^n%s", pts, reason);
    }
}

public Event_DeathMsg() {
    new killer = read_data(1), victim = read_data(2), headshot = read_data(3);
    if (is_user_connected(victim) && g_IsJournalist[victim]) {
        g_IsFilming[victim] = false;
        if (!is_user_bot(victim)) set_view(victim, CAMERA_NONE);
        ResetVisualEffectsOnly(victim);
    }
    if (is_user_connected(victim)) {
        for (new id = 1; id <= 32; id++) {
            if (!is_user_alive(id) || !g_IsJournalist[id] || !g_IsFilming[id] || id == killer || id == victim) continue;
            new bool:seeV = IsEntityInCamera(id, victim), bool:seeK = (is_user_alive(killer) && IsEntityInCamera(id, killer));
            if (seeV && seeK) ShowScoreAlert(id, headshot ? 30 : 25, headshot ? "DUEL COMPLET + HEADSHOT FILME !" : "DUEL COMPLET !", false);
            else if (seeV || seeK) ShowScoreAlert(id, headshot ? 15 : 10, headshot ? "HEADSHOT FILME EN DIRECT !" : "ELIMINATION CAPTUREE !", false);
        }
    }
    CheckOnlyJournalistsLeft();
}

CheckOnlyJournalistsLeft() {
    new aliveSoldiers[3], aliveJournalists[3];
    for (new id = 1; id <= 32; id++) {
        if (!is_user_alive(id)) continue;
        new team = get_user_team(id);
        if (team == 1 || team == 2) { if (g_IsJournalist[id]) aliveJournalists[team]++; else aliveSoldiers[team]++; }
    }
    for (new team = 1; team <= 2; team++) {
        new enemy = (team == 1) ? 2 : 1;
        if (aliveSoldiers[team] == 0 && aliveJournalists[team] > 0 && aliveSoldiers[enemy] > 0) {
            for (new id = 1; id <= 32; id++) {
                if (is_user_alive(id) && get_user_team(id) == team && g_IsJournalist[id]) {
                    g_IsFilming[id] = false;
                    if (!is_user_bot(id)) set_view(id, CAMERA_NONE);
                    ResetVisualEffectsOnly(id); user_silentkill(id);
                }
            }
        }
    }
}

public Event_BombPlanted() { CheckObjectiveEvent(30, "EXCLU : POSE DE BOMBE FILMEE !", true); }
public Event_BombDefused() { CheckObjectiveEvent(35, "EXCLU : DESAMORCAGE HEROIQUE !", true); }
public Event_HostageRescued() { CheckObjectiveEvent(25, "EXCLU : OTAGE SECOURU EN DIRECT !", false); }

CheckObjectiveEvent(pts, const msg[], bool:isBombJackpot) {
    new loguser[80], name[32]; read_logargv(0, loguser, charsmax(loguser)); parse_loguser(loguser, name, charsmax(name));
    new actor = get_user_index(name);
    if (!is_user_alive(actor)) return;
    for (new id = 1; id <= 32; id++) {
        if (is_user_alive(id) && g_IsJournalist[id] && g_IsFilming[id] && IsEntityInCamera(id, actor)) ShowScoreAlert(id, pts, msg, isBombJackpot);
    }
}

public Event_BombExploded() {
    new c4 = engfunc(EngFunc_FindEntityByString, -1, "classname", "grenade");
    while (c4 > 0) {
        new model[32]; pev(c4, pev_model, model, charsmax(model));
        if (containi(model, "c4") != -1) {
            new Float:c4Origin[3];
            pev(c4, pev_origin, c4Origin);
            c4Origin[2] += 45.0;
for (new id = 1; id <= 32; id++) {
if (is_user_alive(id) && g_IsJournalist[id] && g_IsFilming[id] && IsPointInCamera(id, c4Origin)) {
ShowScoreAlert(id, 50, "JACKPOT : EXPLOSION FILMEE A DISTANCE !", true);
}
}
break;
}
c4 = engfunc(EngFunc_FindEntityByString, c4, "classname", "grenade");
}
}
bool:IsEntityInCamera(observer, target) {
new Float:targetOrigin[3];
pev(target, pev_origin, targetOrigin);
return IsPointInCamera(observer, targetOrigin);
}
bool:IsPointInCamera(observer, Float:targetOrigin[3]) {
new Float:obsOrigin[3], Float:obsViewOfs[3];
pev(observer, pev_origin, obsOrigin); pev(observer, pev_view_ofs, obsViewOfs);
obsOrigin[0] += obsViewOfs[0]; obsOrigin[1] += obsViewOfs[1]; obsOrigin[2] += obsViewOfs[2];
new Float:vAngles[3], Float:vForward[3], Float:vToTarget[3];
pev(observer, pev_v_angle, vAngles); engfunc(EngFunc_MakeVectors, vAngles); global_get(glb_v_forward, vForward);
vToTarget[0] = targetOrigin[0] - obsOrigin[0]; vToTarget[1] = targetOrigin[1] - obsOrigin[1]; vToTarget[2] = targetOrigin[2] - obsOrigin[2];
new Float:len = floatsqroot(vToTarget[0]*vToTarget[0] + vToTarget[1]*vToTarget[1] + vToTarget[2]*vToTarget[2]);
if (len == 0.0 || len > 2500.0) return false;
vToTarget[0] /= len; vToTarget[1] /= len; vToTarget[2] /= len;
if ((vForward[0]*vToTarget[0] + vForward[1]*vToTarget[1] + vForward[2]*vToTarget[2]) < 0.82) return false;
new tr = create_tr2();
engfunc(EngFunc_TraceLine, obsOrigin, targetOrigin, IGNORE_MONSTERS, observer, tr);
new Float:fraction; get_tr2(tr, TR_flFraction, fraction); free_tr2(tr);
return (fraction == 1.0);
}