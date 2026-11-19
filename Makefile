# Berichtsheft — Build & Release
#
# WICHTIG: Der Release-Tarball darf NUR Produktions-Abhaengigkeiten enthalten.
# Wird `composer install` OHNE --no-dev ausgefuehrt, landet u.a. der
# nextcloud/ocp-Stub (dev-stableXX) im vendor/ und ueberschattet auf der
# Zielinstanz die echten OCP-Klassen -> Fatal Error ("ueber den Release gibt es
# einen Fehler, beim Selbstbau nicht"). Das `dist`-Target unten macht es korrekt.
#
# App-Store-Release (`make appstore`) braucht zusaetzlich:
#   - den privaten Schluessel + das von Nextcloud ausgestellte Zertifikat
#     ($(CERT_DIR)/berichtsheft.key und .crt) — NIE ins Repo legen,
#   - eine beliebige Nextcloud-Installation fuer `occ integrity:sign-app`
#     (Pfad per OCC=... ueberschreibbar).
# Beispiel (WSL):
#   make appstore CERT_DIR=/mnt/c/Users/Admin/.nextcloud/certificates

APP_ID  := berichtsheft
VERSION := $(shell sed -n 's:.*<version>\(.*\)</version>.*:\1:p' appinfo/info.xml)
DIST    := dist
PKG     := $(DIST)/$(APP_ID)-$(VERSION).tar.gz

# Im Release enthaltene Laufzeit-Dateien (KEIN node_modules/src/tests/.git/dist).
RUNTIME := appinfo composer.json css img js lib templates vendor

# App-Store-Signierung
OCC      ?= php /root/nextcloud-dev/nextcloud/occ
CERT_DIR ?= $(HOME)/.nextcloud/certificates
KEY      := $(CERT_DIR)/$(APP_ID).key
CRT      := $(CERT_DIR)/$(APP_ID).crt
STAGE    := $(DIST)/stage

.PHONY: dist appstore package-signed appid-signature deps build clean

## dist: Produktions-Release-Tarball bauen (dist/berichtsheft-<version>.tar.gz)
dist: clean deps build
	@mkdir -p $(DIST)
	tar czf $(PKG) --transform 's,^,$(APP_ID)/,' $(RUNTIME)
	@echo ">> Release fertig: $(PKG) (Version $(VERSION))"

## appstore: signiertes App-Store-Paket bauen (Tarball + .sig fuer den Store-Upload)
appstore: clean deps build package-signed

## package-signed: aus dem aktuellen Stand (ohne Neubau) signiertes Paket packen
package-signed:
	@test -f "$(KEY)" || { echo "!! Schluessel fehlt: $(KEY)"; exit 1; }
	@test -f "$(CRT)" || { echo "!! Zertifikat fehlt: $(CRT)"; exit 1; }
	rm -rf $(STAGE) && mkdir -p $(STAGE)/$(APP_ID)
	cp -r $(RUNTIME) $(STAGE)/$(APP_ID)/
	rm -f $(STAGE)/$(APP_ID)/appinfo/signature.json
	# 1) Code-Signatur (appinfo/signature.json) fuer die Integritaetspruefung
	$(OCC) integrity:sign-app --path="$(abspath $(STAGE)/$(APP_ID))" \
		--privateKey="$(KEY)" --certificate="$(CRT)"
	# 2) Tarball aus genau dem signierten Stand
	tar czf $(PKG) -C $(STAGE) $(APP_ID)
	# 3) Tarball-Signatur fuer das Store-Release-Formular
	openssl dgst -sha512 -sign "$(KEY)" $(PKG) | openssl base64 -A > $(PKG).sig
	rm -rf $(STAGE)
	@echo ">> App-Store-Paket fertig: $(PKG)"
	@echo ">> Signatur (ins Store-Formular kopieren): $(PKG).sig"

## appid-signature: einmalig fuer die App-Registrierung im Store (Signatur der App-ID)
appid-signature:
	@test -f "$(KEY)" || { echo "!! Schluessel fehlt: $(KEY)"; exit 1; }
	@printf '%s' "$(APP_ID)" | openssl dgst -sha512 -sign "$(KEY)" | openssl base64 -A; echo

## deps: PHP-Abhaengigkeiten OHNE Dev (verhindert OCP-Stub im Release)
deps:
	composer install --no-dev --optimize-autoloader --no-scripts --no-interaction

## build: Frontend (js/, css/) aus src/ bauen
build:
	npm ci
	npm run build

## clean: Build-Ausgaben entfernen
clean:
	rm -rf js css
