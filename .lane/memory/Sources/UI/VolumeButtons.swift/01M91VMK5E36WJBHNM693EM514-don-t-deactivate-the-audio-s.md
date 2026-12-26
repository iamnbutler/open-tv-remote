---
id: 01M91VMK5E36WJBHNM693EM514
anchor: func stop
created: 2026-12-05T01:03:32Z
norm: '1'
---

Don't deactivate the audio session or drop the outputVolume observer as soon as the volume is restored: the slider set is async and only lands later. Wait for VolumeHold's .restored (or the timeout), or the phone is left at the resting 0.5 in other apps.
