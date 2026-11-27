# AGENTS.md — `smart_cloud_sync_kit`

Reusable Flutter backend companion package (`Keshab1997/smart_cloud_sync_kit`). Keep transport/auth/sync controllers decoupled from Material 3 widgets, preserve Safe-Boot offline fallback when credentials are absent, and provide fake/in-memory backends for fast widget tests.

- Fast gate: `python3 tool/preflight.py`
- Full check: `flutter analyze --fatal-infos && flutter test`
