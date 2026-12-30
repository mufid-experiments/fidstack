---
forms: seed, seeds, seeded, seeding
---

# `backfill` instead of `seed`

Filling in existing data, or moving it between databases, is a `backfill`.

| Disliked | Preferred |
| --- | --- |
| `seedLegacyUsers` | `backfillLegacyUsers` |

`seed` is fine for development data, like Rails `db/seeds.rb`.
