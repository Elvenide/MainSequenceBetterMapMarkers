<p align="center">
  <img src="icon.png" alt="Elvenide's Better Map Markers" width="128" height="128" />
</p>

# Elvenide's Better Map Markers

**Elvenide's Better Map Markers** enhances *Main Sequence*'s built-in Map Markers system with custom marker colors, named off-screen HUD directional arrows, live player tracking markers, and custom save-safe waypoints, built with UE4SS Lua.

It is designed to feel native to the base game—matching its exact UI style—and is **100% save-safe and removable** without adding custom items, machines, or save dependencies.

## Getting Started

- **[Getting Started & Installation Guide](docs/get-started.md)**

## Features

- **Custom Marker Colors & Per-Marker Rules**: Adds a colored Edit button next to every checkbox in the World Map's **Map Markers** list so you can assign a distinct color and per-marker visibility rules (Max Distance & Environment, defaulting to `Inherit`) to each station, ship, destination, player, or custom waypoint.
- **Distance & Environment Visibility Rules**: Click the Settings gear icon in the top-right of the **Map Markers** header bar to configure global default visibility rules for all markers—separate **Max Distance** presets (`Any Distance`, `25 m`–`25 km`) and **Environment** scopes (`Everywhere`, `Solar System`, `Sector`)—with per-marker overrides in the Edit Marker / Waypoint dialog (including **Only show while flying ships**, plus **Same Station** for custom waypoints created inside a station).
- **Enhanced HUD Markers & Directional Arrows**: Tints both off-screen directional arrows and on-screen HUD marker cards to match your chosen color, and displays the marker's name alongside its distance on off-screen arrows.
- **Live Player Markers**: Adds toggle checkboxes and edit buttons next to each player in the Map Markers list so you can track teammates' live positions on your HUD.
- **Custom Waypoints**: Press U (rebindable in **Settings → Controls**) to open a native-styled Waypoint dialog at your exact camera location—set a custom name, pick a palette color, configure visibility rules, or edit/delete existing waypoints. All custom waypoints appear at the bottom of the Map Markers list and are persisted locally per save (zero save-file mutation).

## Screenshots

### Colored & Named HUD Markers
![Colored and named HUD markers](docs/images/hud-markers.png)

### Map Markers UI (Palette Pickers, Players & Custom Waypoints)
![Map Markers UI management](docs/images/map-management.png)

### Waypoint Creation & Editing Dialog
![Waypoint editor dialog](docs/images/waypoint-editor.png)

## Controls

- **Create Waypoint**: U (rebindable in **Settings → Controls** under **Create Waypoint**, stored in `ElvenidesBetterMapMarkers/config.json` under `"CreateWaypointKey"`).

## Credits

**Elvenide's Better Map Markers** is created and maintained by Elvenide. This is an unofficial mod and I'm not affiliated with Main Sequence.

> If you have questions or run into issues, feel free to reach out in #modding-guides within the [official Main Sequence Discord server](https://discord.com/invite/uy8w2pTcQE).