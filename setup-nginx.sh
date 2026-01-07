#!/bin/bash

# Script para configurar Nginx automáticamente para proyectos Docker
# Autor: Angie
# Uso: ./setup-nginx.sh

set -e

echo "🚀 Configurador automático de Nginx para proyectos Docker"
echo "=========================================================="
echo ""

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Función para mostrar errores
error() {
    echo -e "${RED}❌ Error: $1${NC}"
    exit 1
}

# Función para mostrar éxito
success() {
    echo -e "${GREEN}✅ $1${NC}"
}

# Función para mostrar advertencias
warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

# Verificar que se ejecuta como root
if [ "$EUID" -ne 0 ]; then 
    error "Este script debe ejecutarse como root. Usa: sudo ./setup-nginx.sh"
fi

# Verificar que Nginx esté instalado
if ! command -v nginx &> /dev/null; then
    warning "Nginx no está instalado. ¿Deseas instalarlo ahora? (s/n)"
    read -r install_nginx
    if [ "$install_nginx" = "s" ]; then
        echo "Instalando Nginx..."
        if command -v dnf &> /dev/null; then
            dnf install -y nginx
        elif command -v apt &> /dev/null; then
            apt update && apt install -y nginx
        else
            error "No se pudo determinar el gestor de paquetes"
        fi
        systemctl enable nginx
        systemctl start nginx
        success "Nginx instalado correctamente"
    else
        error "Nginx es necesario para continuar"
    fi
fi

# Solicitar información del proyecto
echo ""
echo "📝 Información del proyecto:"
echo "----------------------------"
echo ""

read -p "Nombre del proyecto (ej: ghost): " PROJECT_NAME
if [ -z "$PROJECT_NAME" ]; then
    error "El nombre del proyecto no puede estar vacío"
fi

read -p "Dominio completo (ej: app.example.com): " DOMAIN
if [ -z "$DOMAIN" ]; then
    error "El dominio no puede estar vacío"
fi

read -p "Puerto local del contenedor (ej: 3010): " PORT
if [ -z "$PORT" ]; then
    error "El puerto no puede estar vacío"
fi

read -p "Tamaño máximo de archivo en MB (default: 100): " MAX_SIZE
MAX_SIZE=${MAX_SIZE:-100}

read -p "¿El proyecto usa WebSockets? (s/n, default: s): " USE_WS
USE_WS=${USE_WS:-s}

read -p "¿Habilitar SSL con Certbot después? (s/n, default: n): " USE_SSL
USE_SSL=${USE_SSL:-n}

echo ""
echo "🔍 Resumen de configuración:"
echo "----------------------------"
echo "Proyecto: $PROJECT_NAME"
echo "Dominio: $DOMAIN"
echo "Puerto: $PORT"
echo "Tamaño máximo: ${MAX_SIZE}M"
echo "WebSockets: $USE_WS"
echo "SSL con Certbot: $USE_SSL"
echo ""

read -p "¿Es correcto? (s/n): " CONFIRM
if [ "$CONFIRM" != "s" ]; then
    error "Configuración cancelada por el usuario"
fi

# Crear directorio de configuración si no existe
NGINX_CONF_DIR="/etc/nginx/conf.d"
if [ ! -d "$NGINX_CONF_DIR" ]; then
    mkdir -p "$NGINX_CONF_DIR"
fi

CONF_FILE="$NGINX_CONF_DIR/${PROJECT_NAME}.conf"

# Verificar si ya existe una configuración
if [ -f "$CONF_FILE" ]; then
    warning "Ya existe una configuración para $PROJECT_NAME"
    read -p "¿Deseas sobrescribirla? (s/n): " OVERWRITE
    if [ "$OVERWRITE" != "s" ]; then
        error "Operación cancelada"
    fi
    # Hacer backup
    cp "$CONF_FILE" "${CONF_FILE}.backup.$(date +%Y%m%d_%H%M%S)"
    success "Backup creado de la configuración anterior"
fi

# Crear configuración de Nginx
echo ""
echo "📄 Creando configuración de Nginx..."

cat > "$CONF_FILE" << EOF
# Configuración de Nginx para $PROJECT_NAME
# Generado automáticamente el $(date)
# Dominio: $DOMAIN
# Puerto: $PORT

server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN;

    # Tamaño máximo de archivos
    client_max_body_size ${MAX_SIZE}M;

    # Logs
    access_log /var/log/nginx/${PROJECT_NAME}_access.log;
    error_log /var/log/nginx/${PROJECT_NAME}_error.log;

    location / {
        proxy_pass http://127.0.0.1:$PORT;
        proxy_http_version 1.1;
        
        # Headers básicos
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Forwarded-Host \$host;
        proxy_set_header X-Forwarded-Port \$server_port;
EOF

# Añadir soporte WebSocket si es necesario
if [ "$USE_WS" = "s" ]; then
cat >> "$CONF_FILE" << EOF
        
        # WebSocket support
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
EOF
fi

cat >> "$CONF_FILE" << EOF
        
        # Timeouts
        proxy_read_timeout 300s;
        proxy_connect_timeout 75s;
        proxy_send_timeout 300s;
        
        # Buffering
        proxy_buffering off;
        proxy_request_buffering off;
    }

    # Ruta para health checks
    location /health {
        access_log off;
        return 200 "OK";
        add_header Content-Type text/plain;
    }
}
EOF

success "Configuración creada: $CONF_FILE"

# Validar configuración de Nginx
echo ""
echo "🔍 Validando configuración de Nginx..."
if nginx -t 2>&1 | grep -q "syntax is ok"; then
    success "Configuración válida"
else
    error "La configuración tiene errores. Revisa el archivo: $CONF_FILE"
fi

# Recargar Nginx
echo ""
echo "🔄 Recargando Nginx..."
systemctl reload nginx
success "Nginx recargado correctamente"

# Verificar que el servicio esté corriendo
if ! systemctl is-active --quiet nginx; then
    error "Nginx no está corriendo. Revisa los logs: journalctl -xeu nginx"
fi

# Mostrar estado
echo ""
echo "📊 Estado de Nginx:"
systemctl status nginx --no-pager -l | head -n 5

# Configurar SSL si se solicitó
if [ "$USE_SSL" = "s" ]; then
    echo ""
    warning "Configuración SSL"
    echo "Para configurar SSL automáticamente con Certbot:"
    echo ""
    
    # Verificar si certbot está instalado
    if ! command -v certbot &> /dev/null; then
        echo "1. Instala Certbot:"
        if command -v dnf &> /dev/null; then
            echo "   sudo dnf install -y certbot python3-certbot-nginx"
        elif command -v apt &> /dev/null; then
            echo "   sudo apt install -y certbot python3-certbot-nginx"
        fi
        echo ""
    fi
    
    echo "2. Ejecuta:"
    echo "   sudo certbot --nginx -d $DOMAIN"
    echo ""
    warning "IMPORTANTE: Asegúrate de que el DNS apunte a este servidor antes de ejecutar certbot"
fi

# Abrir puertos en el firewall si es necesario
echo ""
if command -v firewall-cmd &> /dev/null; then
    echo "🔥 Configurando firewall (firewalld)..."
    if ! firewall-cmd --list-services | grep -q "http"; then
        firewall-cmd --permanent --add-service=http
        success "Puerto HTTP (80) abierto"
    fi
    if ! firewall-cmd --list-services | grep -q "https"; then
        firewall-cmd --permanent --add-service=https
        success "Puerto HTTPS (443) abierto"
    fi
    firewall-cmd --reload
    success "Firewall actualizado"
elif command -v ufw &> /dev/null; then
    echo "🔥 Configurando firewall (ufw)..."
    ufw allow 80/tcp
    ufw allow 443/tcp
    success "Puertos HTTP/HTTPS abiertos"
fi

# Resumen final
echo ""
echo "=========================================================="
echo "✨ ¡Configuración completada exitosamente!"
echo "=========================================================="
echo ""
echo "📋 Detalles:"
echo "  • Dominio: $DOMAIN"
echo "  • Puerto interno: $PORT"
echo "  • Archivo de configuración: $CONF_FILE"
echo "  • Logs de acceso: /var/log/nginx/${PROJECT_NAME}_access.log"
echo "  • Logs de errores: /var/log/nginx/${PROJECT_NAME}_error.log"
echo ""
echo "🌐 Accede a tu aplicación en:"
echo "  http://$DOMAIN"
echo ""

if [ "$USE_SSL" != "s" ]; then
    echo "🔒 Para habilitar HTTPS:"
    echo "  sudo certbot --nginx -d $DOMAIN"
    echo ""
fi

echo "📝 Comandos útiles:"
echo "  • Ver logs: sudo tail -f /var/log/nginx/${PROJECT_NAME}_error.log"
echo "  • Recargar Nginx: sudo systemctl reload nginx"
echo "  • Editar config: sudo nano $CONF_FILE"
echo "  • Probar config: sudo nginx -t"
echo ""

echo "💡 No olvides:"
echo "  1. Configurar el DNS en Cloudflare apuntando a este servidor"
echo "  2. Asegurarte de que el contenedor Docker esté corriendo en el puerto $PORT"
echo "  3. Verificar que el firewall permita tráfico HTTP/HTTPS"
echo ""
