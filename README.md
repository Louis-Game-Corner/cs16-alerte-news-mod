====================================================================
        ALERTE NEWS - DUEL MEDIATIQUE (v1.0)
        Un mod original pour Counter-Strike 1.6
        Auteur : LouisGameCorner
====================================================================

1. PREREQUIS
------------
- Counter-Strike 1.6 (Steam)
- Metamod + AMX Mod X 1.8.2 (ou plus recent) installes sur le serveur
  ou votre partie locale.
- Les modules AMX Mod X suivants doivent etre actives dans le fichier
  "cstrike\addons\amxmodx\configs\modules.ini" (enlevez le ";" devant) :
  * engine
  * fun
  * fakemeta
  * hamsandwich

2. INSTALLATION (EN 2 ETAPES)
-----------------------------
Etape A : Copiez le dossier "cstrike" fourni dans ce pack et collez-le
          directement dans votre dossier "Half-Life" (fusionnez les
          dossiers lorsque Windows vous le demande).

Etape B : Ouvrez le fichier "cstrike\addons\amxmodx\configs\plugins.ini"
          avec le Bloc-notes, allez tout en bas et ajoutez la ligne :
          alerte_news.amxx

(Optionnel) Pour voir le costume VIP du journaliste en jeu, ouvrez la
console (touche ²) et tapez : cl_minmodels 0

3. CONCEPT ET REGLES DU JEU
---------------------------
Au debut de chaque manche, 1 joueur par equipe (Terroriste et Counter)
est automatiquement designe REPORTER DE TERRAIN (rotation equitable
a chaque tour).

Les deux reporters s'affrontent dans un duel d'audimat en direct :
l'objectif est de filmer un maximum d'actions spectaculaires et de
survivre jusqu'a la fin de la manche !

Equipement et commandes du Reporter :
- Apparence : Costume VIP (camera en main en vue externe).
- Slot 3 (Couteau) : CAMERA VIDEO.
  * Hors tournage : Vue a la 3e personne et course rapide.
  * Clic droit : Active/Desactive l'enregistrement [ O REC ]
    (passage en 1re personne, zoom optique, filtre VHS vert, vitesse
    reduite et bip sonore).
- Slot 2 (Pistolet) : P228 d'auto-defense avec 1 seul chargeur.
- Achats et ramassage d'armes interdits. Si le reporter apparait avec
  la bombe C4, elle est automatiquement deposee au sol pour son equipe.
- Si tous les soldats d'une equipe meurent, le reporter de cette equipe
  est automatiquement elimine pour conclure la manche.

4. BAREME DES POINTS D'AUDIMAT
------------------------------
Toutes les actions doivent etre filmees en mode [ O REC ] avec une
ligne de vue directe (sans mur entre la camera et l'action) :

- Cadrer un ennemi en direct (1,2 seconde) : +2 pts
- Elimination simple (tueur ou victime cadre) : +10 pts
- Headshot filme en direct : +15 pts
- Duel complet (tueur + victime dans le cadre) : +25 pts
- Duel complet avec Headshot : +30 pts
- Sauvetage d'un otage filme en direct : +25 pts
- Pose de la bombe C4 filmee (Jingle Breaking News) : +30 pts
- Desamorcage de la bombe filme (Jingle Breaking News) : +35 pts
- Explosion de la bombe filmee a distance (Jingle Breaking News) : +50 pts
- Bonus Reporter Survivant en fin de manche : +15 pts

A la fin de chaque round, un Flash Info geant annonce a tout le serveur
le vainqueur de la bataille de l'audimat !
====================================================================

Warning : béta testé sur cartes de_
