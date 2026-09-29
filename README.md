```bash
docker compose exec backend npx prisma migrate dev --name init

docker exec -it todo-postgres psql \
  -U username \
  -d dbname

SELECT * FROM users;
```

# TODO

## accounts/social
- verify/change email
- profiles/friends/chats
- guest accounts
- delete account

## gaming
- local multiplayer & controller support
- online multiplayer & host/join games
- acheivements
- game history

## mini-games
### 4 player
- button masher
- race
- dodge enemies
- russian roulette
- hot potato
- draw the line
### 2v2
- pong
### 1v3
- pacman
- one kill all
- all kill one


# Points
- **Major**: Frontend + Backend Frameworks **+2pts**
- **Minor**: Prisma ORM **+1pts**
- **Minor**: Google OAuth2 **+1pts**
- **Minor**: TOTP 2FA **+1pts**
- **Major**: Web-based game **+2pts**
- **Major**: Remote players **+2pts**
- **Major**: 3+ players **+2pts**
- **Major**: user profiles management **+2pts**
- **Major**: profiles/friends/chats **+2pts**
- **Major**: Real-time update (websocket/socket.io) **+2pts**
- **Major**: AI Opponent **+2pts**
- **Minor**: PWA **+1pts**
- **Minor**: Multi-Browser Support **+1pts**
- **Minor**: game history and achievements **+1pts**
- **Minor**: advanced chat **+1pts**
- **Minor**: game customization **+1pts**
