FROM nginx:1.27-alpine

ARG BUILD_SHA=dev

LABEL org.opencontainers.image.source="https://github.com/Sairaviteja6/devops-intern-final" \
      org.opencontainers.image.description="Non-root NGINX web application for DevOps Intern Final Assessment" \
      org.opencontainers.image.revision="${BUILD_SHA}"

COPY nginx.conf /etc/nginx/nginx.conf
COPY index.html /usr/share/nginx/html/index.html

RUN sed -i "s/__BUILD_SHA__/${BUILD_SHA}/g" /etc/nginx/nginx.conf /usr/share/nginx/html/index.html && \
    chown -R 101:101 /etc/nginx /usr/share/nginx/html /var/cache/nginx /var/log/nginx

USER 101:101

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/healthz"]

CMD ["nginx", "-g", "daemon off;"]
