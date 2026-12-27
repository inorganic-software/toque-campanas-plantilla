#!/usr/bin/env bash
# Descarga el CLI de toque, comprueba que es el publicado y lo deja en el PATH del job.
#
# El CLI recibe la API key, que puede enviar y gastar créditos. Por eso su checksum se compara
# con el de SHA256SUMS antes de ejecutarlo. Si algo falla, no queda nada en el PATH.
#
# TOQUE_CLI_VERSION fija la versión (por ejemplo, 0.7.0). Sin ella se instala la última.
set -euo pipefail

direccion="https://storage.googleapis.com/prod-el-toque-public-assets/cli"
version="${TOQUE_CLI_VERSION:-}"
destino="${RUNNER_TEMP:-/tmp}/toque-bin"

descarga="$(mktemp -d)"
trap 'rm -rf "$descarga"' EXIT

error() {
  echo "::error::$1 No se ha instalado el CLI de toque."
  exit 1
}

# bajar <ruta en la carpeta pública> <fichero> <qué decir si no se puede>
bajar() {
  local motivo
  if ! motivo="$(curl --fail --silent --show-error --location --proto '=https' --retry 3 \
    --output "$2" "$direccion/$1" 2>&1)"; then
    error "$3 (${motivo##*$'\n'})."
  fi
}

if [ -z "$version" ]; then
  bajar latest/metadata.json "$descarga/metadata.json" "No se ha podido saber cuál es la última versión"
  version="$(jq -r '.version // empty' "$descarga/metadata.json" 2> /dev/null || true)"
  if [ -z "$version" ]; then
    error "El fichero latest/metadata.json no dice cuál es la última versión."
  fi
fi
# La versión forma parte de la dirección: con otra cosa que números y puntos llevaría a otro sitio.
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  error "La versión ${version@Q} no es válida: tiene que ser como 0.7.0, solo con números y puntos."
fi

nombre="toque-$version-linux-amd64"
bajar "versions/$version/SHA256SUMS" "$descarga/SHA256SUMS" \
  "No se han podido descargar los checksums de la versión $version, que existen desde la 0.7.0"
esperado="$(awk -v nombre="$nombre" '$2 == nombre { print $1; exit }' "$descarga/SHA256SUMS")"
if [ -z "$esperado" ]; then
  error "El fichero SHA256SUMS de la versión $version no dice nada de $nombre."
fi

bajar "versions/$version/$nombre" "$descarga/toque" "No se ha podido descargar $nombre"
obtenido="$(sha256sum < "$descarga/toque")"
obtenido="${obtenido%% *}"
if [ "$obtenido" != "$esperado" ]; then
  error "El fichero $nombre no es el publicado: su checksum es $obtenido y tendría que ser $esperado."
fi

mkdir -p "$destino"
install -m 755 "$descarga/toque" "$destino/toque"
"$destino/toque" version

# Las comprobaciones necesitan `toque sms check`, que las versiones antiguas del CLI no tienen.
# La ayuda se guarda antes de buscar en ella: en una tubería, `grep -q` termina en la primera
# coincidencia, el CLI muere a medio escribir y pipefail lo cuenta como fallo, a ratos.
ayuda="$("$destino/toque" sms --help 2>&1)"
if ! grep -Eq '^[[:space:]]+check[[:space:]]' <<< "$ayuda"; then
  echo "::error::Este CLI de toque no tiene el comando 'sms check'. Hace falta una versión más reciente."
  exit 1
fi

if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$destino" >> "$GITHUB_PATH"
fi
