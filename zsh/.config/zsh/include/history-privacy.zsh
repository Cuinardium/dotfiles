# Historial sin secretos.
#
# Por qué existe: zsh-autosuggestions sugiere desde $history, y ~/.zsh_history
# es texto plano con todo lo que tipeaste. Un `export TOKEN=...` de hace tres
# semanas sigue ahí y reaparece como ghost text, en ^P y en fzf.
#
# Dos capas, una sola lista de patrones:
#
#   1. zshaddhistory: la línea no se guarda — ni en el archivo ni en la lista
#      en memoria —, así que nada la puede sugerir ni buscar después. Corre
#      antes de agregar la entrada, por eso el `return 1`.
#   2. ZSH_AUTOSUGGEST_HISTORY_IGNORE: tapa las entradas que YA están en el
#      archivo desde antes de este cambio (el hook no es retroactivo).
#
# El patrón matchea la *forma* de un secreto — prefijos de proveedor, KEY=value,
# Bearer, URLs con user:pass, `-p<pass>` pegado — y no la palabra suelta. Eso es
# deliberado: `kubectl get secrets`, `git commit -m "add tokenizer"` y
# `docker run -e SECRET_SANTA=1` tienen que seguir funcionando, o en dos semanas
# el filtro está comentado. Costo aceptado: `make KEY=1` se bloquea por las dudas.
#
# Fuente de los prefijos: las reglas default de gitleaks.

typeset -g ZSH_SECRETS_PATTERN='(*[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]=*|*[Pp][Aa][Ss][Ss][Ww][Dd]=*|*[Tt][Oo][Kk][Ee][Nn]=*|*[Ss][Ee][Cc][Rr][Ee][Tt]=*|*[Kk][Ee][Yy]=*|*[Bb]earer *|*[Aa]uthorization:*|*--password*|*--token*|*--api-key*|*--secret*|*ghp_*|*gho_*|*ghu_*|*ghs_*|*github_pat_*|*glpat-*|*xox[abposr]-*|*AKIA*|*ASIA*|*AIza*|*ya29.*|*hf_*|*npm_*|*pypi-*|*shpat_*|*dop_v1_*|*dckr_pat_*|*sk_live_*|*sk_test_*|*sk-[A-Za-z0-9](#c20,)*|*sk-(proj|ant|or-v1)-*|*-----BEGIN*|*eyJhbGciOi*|*op://*|*pass show*|*sshpass -p*|*curl -*u *|*://*:*@*|*[ -]-p[A-Za-z0-9](#c8,)*)'

# Capa 1: no guardar.
zshaddhistory() {
  emulate -L zsh
  setopt extendedglob
  [[ $1 != ${~ZSH_SECRETS_PATTERN} ]]
}

# Capa 2: no sugerir lo que quedó guardado antes.
ZSH_AUTOSUGGEST_HISTORY_IGNORE=$ZSH_SECRETS_PATTERN

# Auditoría y limpieza del historial ya escrito.
#   zhist audit  [--all]   qué entradas viejas tienen forma de secreto
#   zhist purge  <texto>   borra las entradas que contengan <texto> (literal)
#
# Nota: se borra la entrada completa en vez de tacharle el secreto, porque
# reescribir el archivo re-serializándolo corrompe los bytes que zsh "metafica"
# (>= 0x83) y las entradas multilínea.
zhist() {
  emulate -L zsh
  local sub=${1:-audit}
  [[ -f ${HISTFILE:-} ]] || { print -u2 "no hay HISTFILE"; return 1 }

  case $sub in
    audit)
      fc -AI 2>/dev/null
      local -a hits
      local line
      while IFS= read -r line; do
        [[ $line == ': '*';'* ]] && line=${line#*;}
        [[ $line == ${~ZSH_SECRETS_PATTERN} ]] && hits+=("$line")
      done < "$HISTFILE"
      if (( ! ${#hits} )); then
        print -r -- "limpio: 0 entradas sospechosas en $HISTFILE"
        return 0
      fi
      print -u2 -r -- "AVISO: lo que sigue son secretos en texto plano."
      print -r -- "${#hits} entradas sospechosas en $HISTFILE:"
      if [[ -n ${2:-} ]]; then print -rl -- $hits
      else print -rl -- $hits[1,20]; (( ${#hits} > 20 )) && print -r -- "  … y $(( ${#hits} - 20 )) más (pasá --all)"
      fi
      ;;
    purge)
      local needle=${2:?uso: zhist purge <texto-literal>}
      fc -AI 2>/dev/null
      local tmp=$(mktemp) || return 1
      awk -v n="$needle" '
        /^: [0-9]+:[0-9]+;/ { if (buf != "" && keep) print buf; buf = $0; keep = 1
                              if (index($0, n)) keep = 0; next }
        { buf = buf "\n" $0; if (index($0, n)) keep = 0 }
        END { if (buf != "" && keep) print buf }' "$HISTFILE" > "$tmp" &&
        mv -- "$tmp" "$HISTFILE"
      print -r -- "purgado: $needle"
      print -r -- "cerrá las otras shells y hacé 'exec zsh': la lista en memoria no se toca."
      ;;
    *) print -u2 "uso: zhist audit [--all] | zhist purge <texto>"; return 1 ;;
  esac
}
