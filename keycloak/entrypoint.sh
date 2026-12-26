#!/bin/bash
# Installs daph's sign-in theme (keycloak/theme/daph) with the BRAND_* settings, then starts Keycloak.
# The same settings brand the portal (daph/entrypoint.sh), so the sign-in page and the portal match.
set -euo pipefail

THEME=/opt/keycloak/themes/daph
LOGIN="$THEME/login"
RES="$LOGIN/resources"

rm -rf "$THEME"
cp -r /opt/keycloak/daph-theme "$THEME"
mkdir -p "$RES/js" "$LOGIN/messages"

# The files of ./brand (logo, favicon, font) are served next to the theme's own images.
if [ -d /brand ]; then
  mkdir -p "$RES/img/brand"
  cp -r /brand/. "$RES/img/brand/"
fi

PRESET_NAME=""
PRESET_ACCENT=""
PRESET_ACCENT_DARK=""
case "$(printf '%s' "${BRAND_PRESET:-}" | tr '[:upper:]' '[:lower:]')" in
  prehead|monitoring)
    PRESET_NAME="prehead"; PRESET_ACCENT="#b45309"; PRESET_ACCENT_DARK="#f59e0b" ;;
  closr|real-estate|real_estate|realestate)
    PRESET_NAME="closr"; PRESET_ACCENT="#166534"; PRESET_ACCENT_DARK="#4ade80" ;;
  stayd|hotels|hotel)
    PRESET_NAME="stayd"; PRESET_ACCENT="#0f766e"; PRESET_ACCENT_DARK="#2dd4bf" ;;
  nautes|financials|financial)
    PRESET_NAME="nautes"; PRESET_ACCENT="#1d4ed8"; PRESET_ACCENT_DARK="#60a5fa" ;;
  scholasticos|scholastic|schools|school)
    PRESET_NAME="scholasticOS"; PRESET_ACCENT="#4f46e5"; PRESET_ACCENT_DARK="#818cf8" ;;
esac

NAME="${BRAND_NAME:-$PRESET_NAME}"
LOGO="${BRAND_LOGO:-}"
LOGO_DARK="${BRAND_LOGO_DARK:-}"
FAVICON="${BRAND_FAVICON:-}"
ACCENT="${BRAND_ACCENT:-$PRESET_ACCENT}"
ACCENT_DARK="${BRAND_ACCENT_DARK:-${ACCENT:-$PRESET_ACCENT_DARK}}"
if [ -z "${BRAND_ACCENT:-}" ] && [ -z "${BRAND_ACCENT_DARK:-}" ] && [ -n "$PRESET_ACCENT_DARK" ]; then
  ACCENT_DARK="$PRESET_ACCENT_DARK"
fi
FONT_FAMILY="${BRAND_FONT_FAMILY:-}"
FONT_CSS="${BRAND_FONT_CSS:-}"
FONT_FILE="${BRAND_FONT_FILE:-}"

# A CSS or JS string literal.
quote() {
  local s="${1//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '"%s"' "$s"
}

# Near-black or near-white text, whichever reads better on a #rgb or #rrggbb color (as daph's brand.ts does).
text_on() {
  local hex="${1#\#}"
  if [[ "$hex" =~ ^[0-9a-fA-F]{3}$ ]]; then
    hex="${hex:0:1}${hex:0:1}${hex:1:1}${hex:1:1}${hex:2:1}${hex:2:1}"
  fi
  if [[ ! "$hex" =~ ^[0-9a-fA-F]{6}$ ]]; then
    echo '#fafafa'
    return
  fi
  local r=$((16#${hex:0:2})) g=$((16#${hex:2:2})) b=$((16#${hex:4:2}))
  # Relative luminance with a gamma of 2, against daph's threshold of 0.179.
  if (( 2126 * r * r + 7152 * g * g + 722 * b * b > 116394750 )); then
    echo '#0a0a0a'
  else
    echo '#fafafa'
  fi
}

# css/brand.css: the font and the accent.
{
  [ -n "$FONT_CSS" ] && echo "@import url($(quote "$FONT_CSS"));"
  if [ -n "$FONT_FAMILY" ] && [ -n "$FONT_FILE" ]; then
    echo "@font-face { font-family: $(quote "$FONT_FAMILY"); src: url($(quote "../img/brand/$FONT_FILE")); font-weight: 100 900; font-style: normal; font-display: swap; }"
  fi
  root=""
  [ -n "$FONT_FAMILY" ] && root+="--login-font: $(quote "$FONT_FAMILY"), system-ui, -apple-system, 'Segoe UI', sans-serif; "
  [ -n "$ACCENT" ] && root+="--accent: $ACCENT; --accent-fg: $(text_on "$ACCENT"); "
  [ -n "$root" ] && echo "html:root { $root}"
  [ -n "$ACCENT_DARK" ] && echo "html:root.pf-v5-theme-dark { --accent: $ACCENT_DARK; --accent-fg: $(text_on "$ACCENT_DARK"); }"
  true
} > "$RES/css/brand.css"

# js/brand.js: the logo in the header and the tab icon, which the stylesheet cannot set.
img() { [ -n "$1" ] && quote "img/brand/$1" || echo '""'; }
cat > "$RES/js/brand.js" <<JS
(function () {
  var base = document.currentScript.src.replace(/js\/brand\.js.*$/, '');
  var logo = $(img "$LOGO"), logoDark = $(img "$LOGO_DARK"), favicon = $(img "$FAVICON");
  var icon = document.querySelector('link[rel="icon"]');
  if (icon) icon.href = base + (favicon || 'img/favicon.svg');
  if (!logo) return;
  document.addEventListener('DOMContentLoaded', function () {
    var header = document.getElementById('kc-header-wrapper');
    if (!header) return;
    var dark = matchMedia('(prefers-color-scheme: dark)');
    var el = document.createElement('img');
    el.className = 'brand-logo';
    el.alt = header.textContent.trim() ? '' : 'daph';
    var pick = function () { el.src = base + (dark.matches && logoDark ? logoDark : logo); };
    pick();
    dark.addEventListener('change', pick);
    header.classList.add('has-logo');
    header.prepend(el);
  });
})();
JS

# The portal's name: the header above the card and the browser tab. A logo without a name shows the logo alone.
# MessageFormat: a single quote is written twice.
title="${NAME:-daph}"
html="$title"
if [ -n "$LOGO" ] && [ -z "$NAME" ]; then html=""; fi
html="${html//&/&amp;}"; html="${html//</&lt;}"; html="${html//>/&gt;}"
cat > "$LOGIN/messages/messages_en.properties" <<PROPS
loginTitle=Sign in to ${title//\'/\'\'}
loginTitleHtml=${html//\'/\'\'}
PROPS

# docker-compose.yml always passes KC_PROXY_HEADERS; Keycloak refuses an empty value, so empty means not set.
if [ -z "${KC_PROXY_HEADERS:-}" ]; then unset KC_PROXY_HEADERS; fi

exec /opt/keycloak/bin/kc.sh "$@"
