# Hinweise für Claude

- **FuFF** heißt immer **F**euer **u**nd **F**lamme **F**ilm. Wenn „fuf“, „FUF“, „faf“, „Pfaff“ oder Ähnliches gesagt oder diktiert wird, ist FuFF gemeint. Geschrieben wird es **immer „FuFF“**: großes F, kleines u, großes F, großes F, also mit Doppel-F am Ende. Nie „FUF“, „FuF“, „Fuff“ oder „FUFF“. Das gilt überall: App, Texte, Commits, Releases, Chat.
- Die App heißt **FuFF Tools** (nicht „FUF Tools“, nicht „FuFF-Tools“ mit Bindestrich). Sie ist gratis und soll Regisseurinnen und Regisseure auf Feuer und Flamme Film aufmerksam machen.
- Grundsatz: Jede Information wird möglichst nur einmal erfasst, alle davon abhängigen Listen aktualisieren sich automatisch.
- Feste Versionen: Nummer in der Datei `VERSION` erhöhen, Text in `docs/release-vX.Y.md`, nach `main` bringen. Der Build legt das Release `vX.Y` dann selbst an. Jeder Push auf `main` erneuert das Release „latest“ als Entwicklungsstand.
- Apple-Signatur: Sind die Secrets `MACOS_CERT_P12`, `MACOS_CERT_PASSWORD`, `NOTARY_KEY_P8`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` gesetzt, signiert der Build mit Developer ID; auf `main` wird die App zusätzlich bei Apple beglaubigt (Notarisierung). Ohne Secrets wird wie früher ad hoc signiert.
