#!/bin/bash

# Script para listar configuraciones de Nginx
# Uso: ./list-nginx-configs.sh

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo "📋 Configuraciones de Nginx"
echo "==========================="
echo ""

NGINX_CONF_DIR="/etc/nginx/conf.d"

if [ ! -d "$NGINX_CONF_DIR" ]; then
    echo "No se encontró el directorio de configuraciones"
    exit 1
fi

# Contar configuraciones
COUNT=$(ls -1 "$NGINX_CONF_DIR"/*.conf 2>/dev/null | wc -l)

if [ "$COUNT" -eq 0 ]; then
    echo "No hay configuraciones en $NGINX_CONF_DIR"
    exit 0
fi

echo -e "${GREEN}Total de configuraciones: $COUNT${NC}"
echo ""

# Listar configuraciones con detalles
for conf in "$NGINX_CONF_DIR"/*.conf; do
    if [ -f "$conf" ]; then
        PROJECT=$(basename "$conf" .conf)
        DOMAIN=$(grep -m1 "server_name" "$conf" | awk '{print $2}' | tr -d ';')
        PORT=$(grep -m1 "proxy_pass" "$conf" | grep -o '[0-9]\+' | head -1)
        
        echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${YELLOW}Proyecto:${NC} $PROJECT"
        echo -e "${YELLOW}Dominio:${NC} $DOMAIN"
        echo -e "${YELLOW}Puerto:${NC} $PORT"
        echo -e "${YELLOW}Archivo:${NC} $conf"
        
        # Verificar si tiene SSL
        if grep -q "listen 443" "$conf" 2>/dev/null; then
            echo -e "${GREEN}SSL: ✓ Habilitado${NC}"
        else
            echo "SSL: ✗ No configurado"
        fi
        
        echo ""
    fi
done

echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "Comandos útiles:"
echo "  • Ver configuración: sudo cat $NGINX_CONF_DIR/PROYECTO.conf"
echo "  • Editar: sudo nano $NGINX_CONF_DIR/PROYECTO.conf"
echo "  • Probar configuración: sudo nginx -t"
echo "  • Recargar Nginx: sudo systemctl reload nginx"
echo "  • Ver logs: sudo tail -f /var/log/nginx/PROYECTO_error.log"
echo ""
