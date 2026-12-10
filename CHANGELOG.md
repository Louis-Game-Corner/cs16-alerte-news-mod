# Changelog

## v1.1 (English)

### New features
- **Multi-language support (EN / FR).** Every text of the mod (HUD, alerts, chat, menu) now comes from `data/lang/alerte_news.txt` and is shown in each player's own language. Adding a language only means adding a new block in that file.
- **In-game menu.** Type `/journaliste` (also `/alerte`, `/alertenews`, `/anews`) in the chat:
  - choose your language (English / Francais, remembered on your client);
  - enable / disable the mod (server admin only, applied at the start of the next round);
  - short "how to play" in the chat.
- **Round recap in the chat.** At the end of every round, the winner and both scores are printed in the chat of every player (three lines, easy to re-read), in addition to the on-screen news flash.
- **Final reporters' duel.** When both teams have no soldier left and both reporters are alive, the two reporters fight each other:
  - both get a full P228 magazine and full backpack ammo (refilled every second);
  - a 30 second countdown is shown to everybody (cvar `alerte_news_duel_time`, 10-120 s);
  - the reporter who kills the other wins a +25 ratings bonus;
  - if time runs out, the reporter with the best ratings survives; on a tie both are eliminated (draw round).
- New cvars: `alerte_news_enable`, `alerte_news_duel_time`, `alerte_news_debug`.

### Fixes
- Reporters can no longer pick up a **shield** lying on the ground.
- Reporters can no longer **rescue hostages**.
- The score alerts ("+X PTS") no longer appear on top of the end-of-round news flash: alerts, camera HUD and points stop when the round ends, and the HUD positions were moved so that texts do not overlap.
- Reporters now get **their own player model back** at the next round (before: forced to the default `terror` / `urban` model).
- Reporter purchases are blocked with the `cstrike` module (`CS_OnBuyAttempt` / `CS_OnBuy`) instead of a long list of console commands. This covers every way of buying.
- A team without soldiers and a reporter alive can no longer stall the round when both teams are in that situation (see final duel).
- A player disconnecting during a round is now taken into account in the survivors check.
- The VIP look now uses `cs_set_user_model`, which is more stable than the previous `FM_SetClientKeyValue` hook.
- The reporter re-equip task can no longer stack up on a player.

### Changes
- Required AMX Mod X version is now **1.8.3 or newer** (1.9 / 1.10 recommended) and the `cstrike` module must be enabled.
- Code fully reorganised and commented in English.
- Removed an unused precached model (`rpgrocket.mdl`).
- Bomb explosion: optional debug lines in the AMXX log (`alerte_news_debug 1`) to help test this rare event.

### Known limits
- Tested on `de_` maps only. Hostage maps (`cs_`) are partially tested; a freeze was reported on `cs_747` and is still under investigation.
- Bomb explosion scoring (+50) is still untested in real conditions.
- Bots can be reporters but never film.

---

## v1.1 (Francais)

### Nouveautes
- **Multi-langue (EN / FR).** Tous les textes du mod (HUD, alertes, chat, menu) viennent de `data/lang/alerte_news.txt` et s'affichent dans la langue de chaque joueur. Ajouter une langue = ajouter un bloc dans ce fichier.
- **Menu in-game.** Tape `/journaliste` (ou `/alerte`, `/alertenews`, `/anews`) dans le chat :
  - choix de la langue (English / Francais, memorise sur ton poste) ;
  - activation / desactivation du mod (admin du serveur uniquement, effet a la manche suivante) ;
  - "comment jouer" en quelques lignes dans le chat.
- **Recap de fin de manche dans le chat.** A chaque fin de manche, le vainqueur et les deux scores sont ecrits dans le chat de tous les joueurs (trois lignes faciles a relire), en plus du flash info a l'ecran.
- **Duel final des reporters.** Quand plus aucun soldat ne reste dans les deux equipes et que les deux reporters sont vivants, ils s'affrontent :
  - les deux ont un chargeur plein et des munitions pleines pour le P228 (recharge chaque seconde) ;
  - un compte a rebours de 30 secondes est affiche a tous (cvar `alerte_news_duel_time`, 10 a 120 s) ;
  - le reporter qui tue l'autre gagne un bonus de +25 d'audimat ;
  - si le temps est ecoule, le reporter avec le meilleur audimat survit ; en cas d'egalite, les deux sont elimines (manche nulle).
- Nouveaux cvars : `alerte_news_enable`, `alerte_news_duel_time`, `alerte_news_debug`.

### Corrections
- Les reporters ne peuvent plus ramasser un **bouclier** au sol.
- Les reporters ne peuvent plus **secourir les otages**.
- Les alertes de score ("+X PTS") ne s'affichent plus par-dessus le flash info de fin de manche : alertes, HUD camera et points s'arretent a la fin de la manche, et les positions des textes ont ete decalees pour qu'ils ne se chevauchent plus.
- Les reporters **retrouvent leur propre modele** de joueur a la manche suivante (avant : modele `terror` / `urban` impose).
- Les achats des reporters sont bloques via le module `cstrike` (`CS_OnBuyAttempt` / `CS_OnBuy`) au lieu d'une longue liste de commandes. Tous les moyens d'achat sont couverts.
- Une equipe sans soldat mais avec son reporter vivant ne bloque plus la manche quand les deux equipes sont dans ce cas (voir duel final).
- Un joueur qui se deconnecte en cours de manche est pris en compte dans la verification des survivants.
- Le costume VIP utilise `cs_set_user_model`, plus stable que l'ancien hook `FM_SetClientKeyValue`.
- La tache de re-equipement du reporter ne peut plus s'empiler sur un joueur.

### Modifications
- La version requise d'AMX Mod X est maintenant **1.8.3 ou plus recente** (1.9 / 1.10 recommandees) et le module `cstrike` doit etre active.
- Code entierement reorganise et commente en anglais.
- Suppression d'un modele precache inutilise (`rpgrocket.mdl`).
- Explosion de la bombe : lignes de debug optionnelles dans le log AMXX (`alerte_news_debug 1`) pour aider a tester cet evenement rare.

### Limites connues
- Teste uniquement sur des cartes `de_`. Les cartes otages (`cs_`) sont partiellement testees ; un freeze a ete signale sur `cs_747` et reste a investiguer.
- Le score de l'explosion de la bombe (+50) n'a pas encore ete teste en conditions reelles.
- Les bots peuvent etre reporters mais ne filment jamais.
