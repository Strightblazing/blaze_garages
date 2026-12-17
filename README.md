# Blaze Garages

Simple garages for **Qbox**, by Blaze Scriptworks. Free and open source (GPL-3.0).

Everything is an ox_lib menu (or Lation UI when `lation_ui` runs), and every garage is built in game with **/garagecreator**: draw the zone, drop the spawn points, done. No restart.

- **Public garages**: walk or drive into the zone. **[E] Open garage** lists your vehicles stored there, with fuel, engine and body. Drive in and **[E] Park vehicle** stores the car you're driving. Both are also in the radial menu while you stand in the zone. Your vehicles stored somewhere else show greyed out, with where they are.
- **Job garages**: locked to a job, a lowest grade and (optionally) on duty. Fleet vehicles each have a **rank range** picked by rank name (lowest and highest rank; same = only that rank), and with **Blaze Mechanic** running, a fleet vehicle with **Open Customize** ticked opens its Customize menu a couple of seconds after you take it out (off unless you tick it) (`Config.Fleet.mechanic`).
  - **Fleet vehicles**: a list you build in the creator (model, name, lowest grade, plate prefix such as `LSPD`, livery, extras, colours, fuel). Anyone allowed spawns one; parking it at any of the job's garages returns it. Not owned, never saved. A limit per player, and they're removed when the player leaves or goes off duty.
  - **Job vehicles**: the boss can hand one of their own cars to the job. It is then stored at the job garage for everyone in the job and saved like any owned car. The boss can give it back to its owner.
- **Gang garages**: locked to a gang. Mark them **Shared** and every member sees every car stored there.
- **Property garages**: qbx_properties' house garages work unchanged (Blaze Garages answers `exports.qbx_garages:RegisterGarage`). Owner and keyholders can use them.
- **Depot**: a car left out at a restart, deleted or destroyed while out goes to the depot. Pay the fee (more for a damaged car) and take it out. A car still sitting empty somewhere in the city can be called back from the depot too.
- **Police impound**: target a vehicle (ox_target), use the radial menu (on-duty police) or call it from your police script. Pick a reason, a release fee and an optional hold (the owner can't get it back before). The owner is told; the fee goes to the officer's job account.
- **My vehicles** (`/mycars`): every car you own and where it is, a waypoint to its garage, **move it to another garage** (fee), **rename** it, **give** it to a player next to you (they accept).
- **Interior garages**: give a garage a GTA interior in the creator. **Go inside** at the top of the garage menu (or **See it inside** on a vehicle, which puts you right next to it), or **[E] Enter garage** at its door when you set one, takes you into your own private copy of it, with your stored vehicles parked in the bays (real colours, mods and damage). Walk up to one for an info card: name, plate (fake plate marked), fuel, engine and body (worn / needs repair), dirt, burst tyres and upgrades. The cars are unlocked and you get the keys as you walk up: get in (**F**), drive to the green exit marker and you come out at the garage's spawn point in your real car, engine running. **E** next to a car (or while in it) drives it out at once. (`Config.Interior.driveToExit = false`: getting in drives you out at once.) More vehicles than bays? **[E]** at the exit shows the next ones. Interiors: mid and 10-car GTA Online garages, a 10-bay showroom hall, an aircraft hangar, two Import/Export office garages (needs bob74_ipl; set the bays in game) or any interior you like (custom).
- **Dirt and tyres** show in every garage, depot and `/mycars` list next to fuel, engine and body.
- **Spawn preview**: look at the car (orbiting camera) before taking it out.
- **Items**: **Fake Plate** (puts a fake plate on your car; the real one stays on file and comes back when you park), **Original Plate** (puts the real plate back now), **Car Contract** (sell your car to a player next to you for a price; both sign; money and keys move).

- **Colour everywhere**: icons are coloured by what they do (green take out / park, gold money, red delete / impound, orange transfer, police blue fleet), fuel / engine / body bars go green, orange or red, and each car's icon shows its worst part. With Lation UI the inside-garage info card is a full card with a coloured row per stat; with ox_lib the same text shows.
- **Transfer here**: your cars stored at another garage show in every public garage menu; pay the transfer fee and it's brought to the garage you stand at. In `/mycars` > Move to another garage, **Transfer here** is pinned on top when you stand in a garage (else **Transfer to the nearest garage**), and every garage shows how far away it is, nearest first.
- **Admin menu** (`/garageadmin`, admins):
  - **Find a vehicle** by plate, owner name, citizen id or model, then: teleport to it, bring it, spawn it next to you, store it in any garage, send it to the depot, clear a police hold, repair and refuel it, get its keys, change owner, change plate, see its history, or **delete it from the database** (type the plate to confirm; logged)
  - **Players online**: everything one player owns
  - **Give a vehicle**: a new owned car for a player, in their default garage or one you pick
  - **Overview**: stored / out / depot / police hold counts and how many cars each garage holds
  - **Cleanup** (shows the count first): lost cars to the depot, old impound records, vehicles whose owner was deleted, vehicles with models your game no longer has
  - **Logs**: the last 50 garage actions, coloured by kind

- **Barrier arms and gates**: car park barrier arms lift and vehicle gates open as you drive up, and close behind you. The arms can't be snapped off any more. Uses GTA's own door system (no other resource), only while you're in a vehicle, and never touches a door another script already controls (locked police or prison gates stay locked). Models, distances and speed in `Config.Barriers`.

## Saving

The server does every write; clients only ask, and every request is checked (owner, job, inside the zone, nobody else in the car, the right vehicle type).

- Taking a car out marks it as out **before** it spawns, so it can't be spawned twice (double click, two players on a shared garage). If the spawn fails it goes straight back.
- Every spawned car carries its database id, so saves always hit the right row (fake plates too).
- Fuel, engine and body of every car that is out are saved every `Config.AutoSaveMinutes` (only cars that changed, in one query), on resource stop and before a txAdmin restart. Parking saves the full mods (colours, parts, extras).
- On start, cars still marked out that are not in the world go to the depot; ones that are (resource restart) are picked up again.
- **/garagecheck &lt;plate&gt;** (admins) opens that vehicle in the admin menu.

## Performance

Idle cost is 0.00 ms. ox_lib zones call enter / exit, the prompt only changes when you get in or out of a vehicle, and menus ask the server once when they open. The server keeps the garages in memory and sends players only the garage that changed. The few timed checks sleep most of the time: placed barriers load in and out every 2 s, barrier arms and gates are checked every 1 s on foot and every 0.15 s while you drive, and the interior-garage check runs 4 times a second only while you are inside one. Per-frame code runs only while an admin uses the creator, while you watch the spawn preview, or while you sit in an interior car (the green exit marker).

## Requirements

- [ox_lib](https://github.com/communityox/ox_lib), [oxmysql](https://github.com/communityox/oxmysql)
- [qbx_core](https://github.com/Qbox-project/qbx_core) and [qbx_vehicles](https://github.com/Qbox-project/qbx_vehicles) (the `player_vehicles` table)
- Optional: [ox_target](https://github.com/communityox/ox_target) (impound by targeting a vehicle), [ox_inventory](https://github.com/communityox/ox_inventory) (the items), [Lation UI](https://lationscripts.com)
- Keys: samy_vehiclekeys, qbx_vehiclekeys, qs-vehiclekeys, wasabi_carlock or MrNewbVehicleKeys are found by themselves (`Config.Keys`). Fuel: the `fuel` statebag (Blaze Fuel, ox_fuel...) or LegacyFuel / cdn-fuel / ps-fuel exports.
- Optional: [Blaze Economy](https://github.com/Strightblazing/blaze_economy) sets the depot, transfer and impound fees; [Blaze Banking](https://github.com/Strightblazing/blaze_banking) (or Renewed-Banking, qb-banking, fd_banking, okokBanking, qb-management) receives society money.

## Install

1. **Stop your old garage script** (qbx_garages, op-garages, qb-garages, jg-advancedgarages...). Two garage scripts fight over the same cars.
2. Put `blaze_garages` in your resources and `ensure blaze_garages` after ox_lib, oxmysql, qbx_core and qbx_vehicles.
3. Give admins the creator: `add_ace group.admin blaze_garages.admin allow`
4. Start the server. The tables are made by themselves (`install/blaze_garages.sql` is there if you'd rather import it), and the standard Qbox garage locations are added once (`Config.StarterGarages`).
5. Items (optional): add `install/items.lua` to `ox_inventory/data/items.lua` and copy `install/images/*.png` to `ox_inventory/web/images/`.
6. sd-phone's garage app: set `System = 'qbx_garages'` in `sd-phone/configs/garages.lua`.

**Coming from another garage script**: on the first start, cars whose garage isn't a Blaze garage move to `Config.DefaultGarage` (stored ones) and the ones left out go to the depot. It runs once and prints how many it moved. Job vehicles from the old script are not carried over: build them as fleet lists in the creator.

Keep `qbx:vehiclePersistenceType` on `semi` (Qbox's default). With `full`, qbx_core respawns cars left out after a restart instead of sending them to the depot.

## The creator

**/garagecreator** lists every garage (with the distance to you) and **New garage**.

- **Show all zones**: shows every garage within 200 m in full colour (see-through walls and floor) (blue public, dark blue job, purple gang, orange depot, teal property, grey closed) with a name tag, its spawn points and door. Stays on while you walk around; turn it off in the same menu
- **Details**: name, id (saved on vehicles; made from the name), type (public, job, gang, depot), vehicles (cars & bikes, aircraft, boats), job or gang, lowest grade, on duty, shared, open
- **Draw a box zone**: a box follows you. Arrow keys size it, Q/E turn it, PgUp/PgDn set the height, Shift goes faster, Enter saves, Backspace cancels
- **Draw a poly zone**: walk around the area and press E at each corner. Backspace undoes, Enter finishes
- **Spawn points**: add one where you stand (or where your vehicle is, with its heading). The first free one is used
- **Map blip**: on/off, sprite, colour, size
- **Barriers & gates**: place barrier arms and vehicle gates at the garage: a see-through copy sits in front of you, move it with the arrows / Q / E / PgUp / PgDn and press Enter. Move or delete them later. They show for everyone near the garage and open as you drive up (`Config.Barriers` lists the models)
- **Fleet vehicles** (job garages): add, edit, reorder, delete
- **Interior**: pick an interior, **set the entrance door** where you stand outside (optional: the garage menu always has Go inside), **set the entry point** inside, **set the vehicle exit** (optional: where the green drive-out marker is; else the entry point), and add, move or delete **bays** where you stand (or where your vehicle is, with its heading). Teleport inside / to the door to check them. Exits use the garage's spawn points
- **Save** / **Delete garage** (cars stored there move to the default garage) / **Close without saving**

While you edit, the zone and the spawn points are drawn in the world.

## Exports

Server:

```lua
exports.blaze_garages:ImpoundVehicle(source, netId, { reason = 'Illegally parked', fee = 1500, holdHours = 0 }) -- checks the officer
exports.blaze_garages:CanImpound(source)
exports.blaze_garages:GetVehicleLocation(plate) -- { garage, state, inWorld }
exports.qbx_garages:RegisterGarage(name, { label, vehicleType = 'car', accessPoints = {{ coords = vec4(...) }}, canAccess = function(source) end })
exports.qbx_garages:GetGarages()
```

Client:

```lua
exports.blaze_garages:OpenImpoundMenu(vehicle) -- the impound form, for police scripts
exports.blaze_garages:CanImpound()
exports.blaze_garages:OpenGarage(id)            -- id: optional, defaults to the garage you stand in
exports.blaze_garages:ParkVehicle()
exports.blaze_garages:OpenMyVehicles()
```

## Config

Everything is in `config.lua`, with a comment on each line: UI (Lation or ox_lib), commands, starter garages, default garage, E key / radial, spawn options (warp in, engine, locked, preview), autosave, keys and fuel, fees and where the money goes, fleet limits, impound jobs / fees / hold / reasons, owner tools, items, creator defaults.

Translations: `locales/en.json`. Copy it to `locales/<code>.json` and set `setr ox:locale <code>`.

## Credits

Item images are from Samuel's Development's free item image library, https://fivem.samueldev.shop/images (CC BY 4.0, https://creativecommons.org/licenses/by/4.0/). The fake plate is "Old style UK number plate" by 20001341 (https://sketchfab.com/3d-models/642321173359494899e82e1f98a41255, CC BY 4.0). Keep these credits if you share the images.

Starter garage locations are Qbox's own (qbx_garages, GPL-3.0).

## Support

Blaze Scriptworks Discord: https://discord.gg/u6b6nCDJMa
