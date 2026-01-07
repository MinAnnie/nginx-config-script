#!/bin/bash

# Script para remover configuraciones de Nginx
# Uso: ./remove-nginx-config.sh

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

error() {
    echo -e "${RED}❌ Error: $1${NC}"
    exit 1
}

success() {
    echo -e "${GREEN}✅ $1${NC}"
}

warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

if [ "$EUID" -ne 0 ]; then 
    error "Este script debe ejecutarse como root. Usa: sudo ./remove-nginx-config.sh"
fi

echo "🗑️  Remover configuración de Nginx"
echo "===================================="
echo ""

# Listar configuraciones disponibles
NGINX_CONF_DIR="/etc/nginx/conf.d"
echo "Configuraciones disponibles:"
echo ""
ls -1 "$NGINX_CONF_DIR"/*.conf 2>/dev/null | while read conf; do
    basename "$conf" .conf
done

echo ""
read -p "Nombre del proyecto a remover: " PROJECT_NAME

if [ -z "$PROJECT_NAME" ]; then
    error "El nombre del proyecto no puede estar vacío"
fi

CONF_FILE="$NGINX_CONF_DIR/${PROJECT_NAME}.conf"

if [ ! -f "$CONF_FILE" ]; then
    error "No existe configuración para $PROJECT_NAME"
fi

echo ""
warning "Vas a remover la configuración de: $PROJECT_NAME"
echo "Archivo: $CONF_FILE"
echo ""
read -p "¿Estás seguro? (escribe 'SI' para confirmar): " CONFIRM

if [ "$CONFIRM" != "SI" ]; then
    error "Operación cancelada"
fi

# Hacer backup antes de eliminar
BACKUP_FILE="${CONF_FILE}.removed.$(date +%Y%m%d_%H%M%S)"
cp "$CONF_FILE" "$BACKUP_FILE"
success "Backup creado: $BACKUP_FILE"

# Eliminar configuración
rm "$CONF_FILE"
success "Configuración eliminada"

# Validar y recargar Nginx
nginx -t
systemctl reload nginx
success "Nginx recargado"

echo ""
echo "✨ Configuración de $PROJECT_NAME removida exitosamente"
echo ""
echo "Si deseas remover también los certificados SSL:"
echo "  sudo certbot delete --cert-name $PROJECT_NAME"
echo ""
