# Assets en animaties — 3D

## Camiel

Het spel gebruikt het Berner-model `assets/characters/berner_lowpoly/berner_lowpoly.glb`: zacht en rond, niet hoekig en niet realistisch. Het bronbestand `berner_lowpoly.blend` staat ernaast; pas het daar aan en exporteer opnieuw als glTF (GLB, +Y omhoog, acties als losse animaties). Het model is één mesh met een skelet van 20 botten, waaronder `eye.L`/`eye.R`, `jaw` en `tongue`, met voeten met tenen, een pluimstaart en een groene halsband met de naam Camiel.

| Animatie | Duur | Gebruik |
|---|---|---|
| `idle` | 2 s, herhaalt | rust, hijgen en kwispelen |
| `walk` | 1 s, herhaalt | lopen |
| `run` | 0,5 s, herhaalt | rennen (nog niet gebruikt) |
| `jump` | 1,25 s | springen |
| `title` | 120 s, herhaalt | titelscherm: spelen, liggen, uitrusten, opstaan |
| `cheer` | 2 s | blije sprongetjes na **Spelen** en op het tuinfeest |

`scripts/characters/camiel_visual.gd` bestuurt `idle`, `walk` en `jump`. Loopanimatie volgt werkelijke verplaatsing; de gedeelde `scripts/camiel_controller.gd` behoudt beweging, botsingen en camera. Via `scripts/characters/eye_look_modifier.gd` kijken de ogen mee naar de kant waar Camiel naartoe draait (maximaal 25°). Het portret in titelscherm, menu en tuinfeest (`scripts/ui/camiel_portrait.gd`) speelt `title` of `idle` en `cheer`. Lesobjecten blijven eenvoudige 3D-vormen.

Het vorige model `assets/characters/camiel/camiel.glb` en zijn generator `scripts/tools/build_camiel_model.py` staan nog in de repository, maar het spel laadt ze niet meer.

Model- en bewegingsprobes zijn geslaagd. Herkenbaarheid als Camiel en prettig animatiegevoel moeten nog door mensen beoordeeld worden.

## Tuin

De bomen, struiken, varens, grasplukjes, bloemen en stenen staan in `assets/environment/garden_plants.glb` (bron: `garden_plants.blend`). `scripts/world/garden_scenery.gd` zet ze als MultiMesh in de tuin en kleurt de bladeren per les. Het speelveld zelf blijft vrij van gras en bloemen, zodat lesvoorwerpen op de grond zichtbaar blijven. Het licht komt deels uit de lucht, met een zachte zonneschaduw, een lichte gloed en iets meer contrast en verzadiging.

## Geluid en UI

Muziek en effecten staan in `assets/audio/`; Nederlandse PCM WAV-spraak en tekstcatalogus in `assets/audio/speech_nl/`. Zie de [audioassetnotities](../assets/audio/README.md). Het gedeelde UI-thema staat in `assets/theme/ui_theme.tres`; iconen worden door `scripts/ui/vector_icon.gd` getekend.

## Historische 2D-assets

De voormalige `assets/camiel/`, `assets/dogs/` en `assets/dogs_side/` horen bij tag `archive/2d-alpha-v0.0.3`. De huidige runtime gebruikt geen `AnimatedSprite2D` of SpriteFrames voor Camiel. De [ontwikkellog](development-log.md) bewaart de oude assetwerkwijze.

## Vacht van Camiel

Lijf, kop, nek, poten en staart vormen één doorlopende huid met het materiaal `Berner_Fur`. De vertexkleur `FurColor` draagt de vachtkleur (rgb) en de haarlengte (alpha, 0 tot 1). `scripts/characters/fur_shells.gd` legt in het spel twaalf haarlagen met `assets/materials/fur_shell.gdshader` over die huid; de haren staan op de UV-map en volgen de animaties. Ogen, neus, onderkaak met tong, pootjes en halsband zijn losse delen zonder vacht.
