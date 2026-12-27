#!/usr/bin/env bash
# Comprueba una campaña con `toque sms check`. No envía nada ni gasta créditos.
# Lo que escribe se queda en el registro y en el resumen de la ejecución, que lee más gente
# que el CSV: por eso no lleva datos de los clientes.
#
# Uso: comprobar-campana.sh campanas/<nombre>
#
# TOQUE_VISTA_PREVIA=si enseña los primeros mensajes, con los datos de esos clientes.
set -euo pipefail

carpeta="${1:?Uso: comprobar-campana.sh campanas/<nombre>}"
carpeta="${carpeta%/}"
nombre="$(basename "$carpeta")"
plantilla="$carpeta/plantilla.txt"
csv="$carpeta/clientes.csv"

if [ -z "${TOQUE_API_KEY:-}" ]; then
  echo "::error::Falta el secreto TOQUE_API_KEY. Créalo en Settings > Secrets and variables > Actions."
  exit 1
fi

faltan=0
for fichero in "$plantilla" "$csv"; do
  if [ ! -f "$fichero" ]; then
    echo "::error::Falta el fichero $fichero"
    faltan=1
  fi
done
if [ "$faltan" -ne 0 ]; then
  exit 1
fi

# Si el CSV empieza sin los nombres de las columnas, toque toma por nombres los datos del primer
# cliente y los escribe en el error. Por eso se mira aquí, y el mensaje no copia la fila.
cabecera="$(LC_ALL=C grep -a -m 1 '[^[:space:]]' "$csv" || true)"
cabecera="${cabecera#$'\xEF\xBB\xBF'}"
if ! LC_ALL=C grep -aEiq '(^|,)[[:space:]"]*phone(_number)?[[:space:]"]*(,|$)' <<< "$cabecera"; then
  echo "::error::La primera fila de $csv tiene que ser la de los nombres de las columnas, separados por comas, y uno tiene que ser phone."
  exit 1
fi

opciones=(--template "$plantilla" --csv "$csv")
if [ "${TOQUE_VISTA_PREVIA:-}" != "si" ]; then
  opciones+=(--no-preview)
fi

set +e
salida="$(toque sms check "${opciones[@]}" 2>&1)"
estado=$?
set -e

printf '%s\n' "$salida"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Campaña \`$nombre\`"
    echo
    echo '```'
    printf '%s\n' "$salida"
    echo '```'
    echo
  } >> "$GITHUB_STEP_SUMMARY"
fi

exit "$estado"
