```bash
docker compose exec backend npx prisma migrate dev --name init

docker exec -it todo-postgres psql \
  -U todo_user \
  -d todo_db

SELECT * FROM users;
```

### check if runmning
```bash
curl http://localhost:3000/health
```

### register
```bash
curl -X POST http://localhost:3000/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"email":"ray@example.com","password":"password123"}'
```

### login
without cookies
```bash
curl -X POST http://localhost:3000/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"ray@example.com","password":"password123"}'
```
with cookies
```bash
curl -i \
  -c cookies.txt \
  -X POST http://localhost:3000/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"ray@example.com","password":"password123"}'
```

### my profile
```bash
curl http://localhost:3000/me \
  -H "Authorization: Bearer $TOKEN"
```

### refresh
```bash
curl \
  -b cookies.txt \
  -X POST http://localhost:3000/auth/refresh
```

### logout
```bash
curl \
  -b cookies.txt \
  -X POST http://localhost:3000/auth/logout
```

### create todo
```bash
curl -X POST http://localhost:3000/todos \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"title":"build mario party"}'
```
