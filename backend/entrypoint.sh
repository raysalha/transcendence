#!/bin/sh

set -e

echo "Running Prisma migrations..."
npx prisma migrate deploy

echo "Generating Prisma Client..."
npx prisma generate

echo "Starting backend..."
exec npm run dev