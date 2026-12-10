====================================================================
        ALERTE NEWS - MEDIA DUEL (v1.1)
        An original mod for Counter-Strike 1.6
        Author: LouisGameCorner
        (Version francaise : LISEZ-MOI.txt)
====================================================================

1. REQUIREMENTS
---------------
- Counter-Strike 1.6 (Steam)
- Metamod + AMX Mod X 1.8.3 or newer (1.9 / 1.10 recommended)
  installed on your server or local game.
- These AMX Mod X modules must be enabled in
  "cstrike\addons\amxmodx\configs\modules.ini" (remove the leading ";"):
  * engine
  * fun
  * fakemeta
  * hamsandwich
  * cstrike        <-- NEW in v1.1

2. INSTALLATION (2 STEPS)
-------------------------
Step A: Copy the provided "cstrike" folder into your "Half-Life" folder
        (merge folders when Windows asks). The language file
        (data\lang\alerte_news.txt) is included.

Step B: Open "cstrike\addons\amxmodx\configs\plugins.ini" with Notepad,
        go to the bottom and add the line:
        alerte_news.amxx

(Optional) To see the reporter's VIP costume in game, open the console
and type: cl_minmodels 0

UPGRADING from v1.0: just replace the files. The "alerte_news.amxx"
line in plugins.ini stays the same.

3. MENU AND LANGUAGE
--------------------
Type in the chat: /journaliste   (or /alerte, /alertenews, /anews)
- Language: English or Francais (each player picks his own).
- Enable / disable the mod: server admin only (flag "i" in users.ini).
  On a listen (non dedicated) server the host is recognised
  automatically. The change applies at the next round.
- How to play: a short reminder in the chat.

Server default language: add "amx_language en" (or "fr") to
"cstrike\addons\amxmodx\configs\amxx.cfg". The "amx_client_languages"
cvar must stay at 1 (default) so each player's choice is used.

Cvars (server.cfg / amxx.cfg):
  alerte_news_enable     1    Enables the mod (applied at next round)
  alerte_news_duel_time  30   Max duration of the final duel, in seconds
  alerte_news_debug      0    1 = write debug lines in the AMXX log

4. CONCEPT AND RULES
--------------------
At the start of every round, 1 player per team (Terrorist and Counter)
is automatically chosen as FIELD REPORTER (fair rotation).

The two reporters fight a live ratings duel: film as many spectacular
actions as possible and survive until the end of the round!

Reporter equipment and controls:
- Look: VIP costume (camera in hand, third-person view). At the next
  round the player gets his usual model back.
- Slot 3 (Knife): VIDEO CAMERA.
  * Not recording: third-person view and fast running.
  * Right click: toggles recording [ O REC ] (first person, optical
    zoom, green VHS filter, reduced speed and a beep).
- Slot 2 (Pistol): P228 self-defence weapon with a single magazine.
- Buying is forbidden. Picking up weapons or shields and rescuing
  hostages are forbidden. If the reporter spawns with the C4, it is
  dropped on the ground for his team.
- If all the soldiers of a team die while the enemy team still has
  some, the reporter of the first team is eliminated to end the round.

FINAL REPORTERS' DUEL
If no soldier is left in either team, the two reporters fight each
other: full ammo for both and a 30 second countdown. The one who kills
the other wins +25 pts. If time runs out, the reporter with the best
ratings survives (tie: both are eliminated, draw round).

5. RATINGS POINTS
-----------------
Every action must be filmed in [ O REC ] mode with a direct line of
sight (no wall between the camera and the action):

- Enemy framed live (1.2 seconds): +2 pts
- Simple kill (killer or victim in frame): +10 pts
- Headshot filmed live: +15 pts
- Full duel (killer + victim in frame): +25 pts
- Full duel with headshot: +30 pts
- Hostage rescue filmed live: +25 pts
- Bomb plant filmed (Breaking News jingle): +30 pts
- Bomb defusal filmed (Breaking News jingle): +35 pts
- Bomb explosion filmed from a distance (Breaking News jingle): +50 pts
- Final duel won against the other reporter: +25 pts
- Surviving reporter bonus at the end of the round: +15 pts

At the end of each round a giant News Flash is shown on screen and the
recap (winner + scores) is printed in everybody's chat.
====================================================================

Warning: tested on de_ maps only. Hostage maps (cs_) are partially
tested (a freeze was reported on cs_747).
