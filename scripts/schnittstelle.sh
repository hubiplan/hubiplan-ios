#!/usr/bin/env bash
# Zieht die aufgezeichneten Antworten des Servers nach, gegen die AntwortenTests die Typen des
# Kerns prüft. Quelle ist ein lokaler Klon von hubiplan (Vorgabe: neben diesem Repository).
#
#   scripts/schnittstelle.sh [Pfad zum hubiplan-Klon]
set -euo pipefail

cd "$(dirname "$0")/.."
QUELLE="${1:-../hubiplan}/backend/config"
ZIEL="Tests/HubiplanKernTests/Schnittstelle"
for datei in app_antworten.json app_schnittstelle.json; do
    if [ ! -f "$QUELLE/$datei" ]; then
        echo "Abbruch: $QUELLE/$datei fehlt." >&2
        exit 2
    fi
    cp "$QUELLE/$datei" "$ZIEL/$datei"
done
echo "Nachgezogen: $ZIEL. Danach scripts/test.sh ausführen."
