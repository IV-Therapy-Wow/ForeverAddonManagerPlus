ForeverAddonManagerPlus 1.1.1

Keep the addons you want for each kind of activity, without having to rebuild your setup every time you move somewhere new.

ForeverAddonManagerPlus saves separate addon profiles for World, City, Instance, Raid, Battleground, and Fishing. You can also keep profiles for your character's class and role. Fishing is selected while a fishing rod is equipped, and places such as Stranglethorn Vale stay under World rather than being treated as a city.

The manager also checks whether the addons currently enabled on your character match the profile for the situation you're in. A circular border around the minimap button shows the result. The synchronized and unsynchronized states can each have their own colour, rainbow, animation effects, Twirl speed, and independently adjustable border thickness. Inner thickness has 25 fine steps, while outer thickness has 8 steps up to 20% larger than its default size. The hover tooltip can show your location, character class and role, synchronization status, and addon list; CPU usage is optional.

The minimap button registers through the standard LibDataBroker and LibDBIcon libraries, making it discoverable by Leatrix Plus's Minimap Button Bag and Kept buttons configuration. Use `/famp status` to verify registration and check the Leatrix Plus bag/exclusion settings in-game. LibDBIcon handles dragging, saved position, and minimap-shape placement. The custom synchronization borders, animations, idle fading, circular-alpha minimap icon, and tooltip remain part of ForeverAddonManagerPlus. The default square LibDBIcon background is hidden. The native Blizzard bronze tracking border has an independent setting with Behind Status Glow (default), Bronze Only, and Off modes. When enabled with the status glow, the native bronze border is rendered underneath it. A separate circular-alpha minimap icon prevents square image corners from appearing behind the custom synchronization ring. When Leatrix Plus enables its standard Hide addon buttons fade, ForeverAddonManagerPlus lets LibDBIcon control that fade instead of competing with it. The position is no longer polled every second; the addon refreshes its placement on minimap-size and display-scale changes. The required libraries are bundled, so Leatrix Plus and Leatrix Maps are not dependencies.

Location changes are handled with a little more care. Passing through a city on a flight path does not trigger its profile, the Deeprun Tram is ignored, and reload reminders stay hidden during combat. When travel or combat ends, the manager checks again and only shows a reminder if the mismatch is still there. It never reloads the UI without your approval.

Settings save as soon as you change them. Reset Defaults affects only the Settings page. To clear every saved profile and preference and start again, use `/famp reset all` and confirm the prompt.

Commands

/famp                         Open or close the manager.
/famp scan                    Refresh the installed-addon inventory.
/famp minimap                 Toggle the minimap button.
/famp cpu                     Toggle the optional CPU readout in the hover tooltip.
/famp location                Report the detected location type and zone.
/famp reload                  Apply the current location profile and reload the UI.
/famp status                  Show startup status, LibDBIcon/Leatrix Plus integration diagnostics, and location-detection/transport-gate state.
/famp reset all               Delete all saved manager profiles and preferences after confirmation.

Location testing:
/famp settype world
/famp settype city
/famp settype instance
/famp settype raid
/famp settype battleground
/famp settype fishing
/famp settype here            Clear a test override and return to actual detection.

Test location overrides are temporary. They clear on a real location or equipment change, on `/reload`, or automatically after 60 seconds. `/famp location` reports the actual detected type even when a temporary test override is active.

Profiles for addons that are not currently installed are retained. An installed-addon scan updates availability; it does not delete saved addon choices. The manager does not modify other addon's SavedVariables.

ForeverAddonManagerPlus is an independent community addon for World of Warcraft: Forever. It is released under the MIT License. The full license is included in this folder. It is not affiliated with or endorsed by Blizzard Entertainment or the operators of WoW Forever.
