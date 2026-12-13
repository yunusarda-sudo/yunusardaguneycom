FROM docker.io/library/node:20-bookworm-slim
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN npm run build
ENV NODE_ENV=production PORT=3005
EXPOSE 3005
CMD ["npm","run","start","--","-p","3005","-H","0.0.0.0"]
