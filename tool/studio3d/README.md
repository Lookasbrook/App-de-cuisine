# Studio 3D

The room of « Ma cuisine » and the appliance pictures are modelled in Swift and rendered offline with SceneKit
(nothing to install on a Mac). The app only shows the resulting pictures: 21 angles of the empty room, one layer per
appliance and per angle, six steps per door.

- `kit.swift`: shapes, materials, lights and the averaging renderer.
- `appliances.swift`: the ten appliances of `seed/appareils.json`.
- `room.swift`: the room, its doors, where appliances stand (`slots`) and what can be touched (`zoneBoxes`).
- `pack.swift`: turns renders into layers.
- `build.sh [workdir]`: renders everything into `assets/kitchen`, `assets/appliances` and `kitchen_room.g.dart`.
