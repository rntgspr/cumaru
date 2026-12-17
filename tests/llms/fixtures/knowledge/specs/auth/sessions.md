---
human_revised: true
name: sessions
summary: "How session credentials are rotated and expired."
depends-on: []
targets: [platform]
---

# Sessions

The `rotate_refresh_token` job replaces every refresh token after 15 minutes
of use. An unrotated token is rejected after 24 hours.
