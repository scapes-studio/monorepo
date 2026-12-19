FROM node:24.22.2-bookworm-slim@sha256:01d566e8d94d8c619591d78652babfccd3c6992a3dffa9ed5ab39e11cf6c70e9

RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium-headless-shell ca-certificates fonts-liberation \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /monitor
RUN npm install --ignore-scripts --no-audit --no-fund playwright-core@1.57.0
COPY check.cjs manifest.sha256 ./
ENV CHROME=/usr/bin/chromium-headless-shell HOME=/tmp
USER node
CMD ["sh", "-c", "node check.cjs || { sleep 20; exec node check.cjs; }"]
