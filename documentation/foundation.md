# Foundation architecture and API

The implemented slice is **Flutter UI → Dart HTTP readiness repository →
AdonisJS 6 → Lucid → MySQL**. The only functional public operation is
`GET /health`. The other mobile tabs explicitly identify themselves as previews.

```mermaid
flowchart LR
  A[Flutter Home and service status] --> B[Dart HTTP client]
  B -->|GET /health| C[AdonisJS health controller]
  C --> D[Lucid database service]
  D --> E[(MySQL InnoDB)]
```

## Implemented data model

```mermaid
erDiagram
  USERS {
    int id PK
    string email UK
    string display_name
    string password_hash
    enum role
    datetime created_at
    datetime updated_at
  }
```

The table is intentionally empty in this phase. Registration and password
hashing are not implemented. The future account flow must normalize email
and assign the default `member` role server-side.

## Health request

No authentication. The service checks that the migrated `users` table is
readable, not that it contains any rows. Responses use `Cache-Control: no-store`.

```http
GET /health HTTP/1.1
Host: 127.0.0.1:3333
Accept: application/json
```

- **200:** `{"data":{"status":"ready"}}`
- **503:** `{"error":{"code":"DATABASE_UNAVAILABLE","message":"The service is not ready."}}`

A runnable request is available in the [Postman collection](postman/lado-b-foundation.postman_collection.json).

As of the foundation, there are no auth, catalog, booking, radio, or
recommendation endpoints. Their planned contracts are not executable evidence.

## Evidence to record

| Scope | Required proof |
| --- | --- |
| UTD 1, partial | Original mark and theme, clickable five-destination shell, credits |
| UTD 2–3, partial | Successful migration, host HTTP readiness, reusable mobile request code, device run |
| UTD 4–18 | Open; linked to future slices in the [tracker](../odd/tasks/lado-b.md) |
| UTD 19–20, partial | Local repository, checks, initial ERD and API contract; team contributions and formal submission still open |

### Observed local checks

- Node 22.22.3: `npm ci`, `npm run typecheck`, `npm test` (one passing
  MySQL-backed test), and `npm run build` succeeded.
- MySQL 8.4.13: `node ace migration:run` applied the first migration.
  The development API returned 503 before migration and 200 afterward.
  The compiled API returned 200 with MySQL and 503 with an unreachable
  database connection.
- Flutter 3.50.1: `flutter pub get --enforce-lockfile`, `flutter analyze`,
  and `flutter test` (seven passing tests) succeeded. The Dart smoke tool
  reused the mobile repository and obtained readiness from the compiled API.
- The native Android/iOS app was not run. The local host did not have an
  Android SDK or an iOS toolchain. The CI workflow was checked locally by
  running its commands, not dispatched on GitHub.
