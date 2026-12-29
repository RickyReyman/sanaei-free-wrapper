FROM ghcr.io/mhsanaei/3x-ui:latest
USER root
RUN apk add --no-cache nginx \
 && mkdir -p /etc/x-ui /var/log/x-ui /var/lib/nginx /var/log/nginx /run/nginx \
 && chown -R 10001:10001 /app /etc/x-ui /var/log/x-ui /var/lib/nginx /var/log/nginx /run/nginx
COPY start.sh /app/start.sh
RUN chmod +x /app/start.sh && chown 10001:10001 /app/start.sh
ENV XUI_ENABLE_FAIL2BAN=false HOME=/tmp
EXPOSE 8080
USER 10001
ENTRYPOINT ["/bin/sh", "/app/start.sh"]
