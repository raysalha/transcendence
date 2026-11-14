-- CreateTable
CREATE TABLE "game_matches" (
    "id" TEXT NOT NULL,
    "gameId" TEXT NOT NULL,
    "roomId" TEXT NOT NULL,
    "maxTurns" INTEGER NOT NULL,
    "totalTurns" INTEGER NOT NULL,
    "durationSeconds" INTEGER NOT NULL DEFAULT 0,
    "startedAt" TIMESTAMP(3),
    "endedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "game_matches_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "game_match_players" (
    "id" TEXT NOT NULL,
    "matchId" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "playerNumber" INTEGER NOT NULL,
    "playerName" TEXT NOT NULL,
    "characterId" INTEGER NOT NULL,
    "placement" INTEGER NOT NULL,
    "stars" INTEGER NOT NULL,
    "coins" INTEGER NOT NULL,
    "isWinner" BOOLEAN NOT NULL DEFAULT false,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "game_match_players_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "minigame_results" (
    "id" TEXT NOT NULL,
    "matchId" TEXT NOT NULL,
    "gameId" TEXT NOT NULL,
    "minigameId" TEXT NOT NULL,
    "roundNumber" INTEGER NOT NULL,
    "userId" TEXT NOT NULL,
    "playerNumber" INTEGER NOT NULL,
    "playerName" TEXT NOT NULL,
    "score" INTEGER NOT NULL,
    "placement" INTEGER NOT NULL,
    "coinsEarned" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "minigame_results_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_achievements" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "achievementId" TEXT NOT NULL,
    "unlockedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "user_achievements_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "game_matches_gameId_key" ON "game_matches"("gameId");

-- CreateIndex
CREATE INDEX "game_matches_endedAt_idx" ON "game_matches"("endedAt");

-- CreateIndex
CREATE INDEX "game_match_players_userId_createdAt_idx" ON "game_match_players"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "game_match_players_userId_placement_idx" ON "game_match_players"("userId", "placement");

-- CreateIndex
CREATE UNIQUE INDEX "game_match_players_matchId_userId_key" ON "game_match_players"("matchId", "userId");

-- CreateIndex
CREATE UNIQUE INDEX "game_match_players_matchId_playerNumber_key" ON "game_match_players"("matchId", "playerNumber");

-- CreateIndex
CREATE INDEX "minigame_results_minigameId_score_idx" ON "minigame_results"("minigameId", "score");

-- CreateIndex
CREATE INDEX "minigame_results_userId_createdAt_idx" ON "minigame_results"("userId", "createdAt");

-- CreateIndex
CREATE INDEX "minigame_results_userId_minigameId_score_idx" ON "minigame_results"("userId", "minigameId", "score");

-- CreateIndex
CREATE UNIQUE INDEX "minigame_results_gameId_minigameId_roundNumber_userId_key" ON "minigame_results"("gameId", "minigameId", "roundNumber", "userId");

-- CreateIndex
CREATE INDEX "user_achievements_unlockedAt_idx" ON "user_achievements"("unlockedAt");

-- CreateIndex
CREATE UNIQUE INDEX "user_achievements_userId_achievementId_key" ON "user_achievements"("userId", "achievementId");

-- AddForeignKey
ALTER TABLE "game_match_players" ADD CONSTRAINT "game_match_players_matchId_fkey" FOREIGN KEY ("matchId") REFERENCES "game_matches"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "game_match_players" ADD CONSTRAINT "game_match_players_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "minigame_results" ADD CONSTRAINT "minigame_results_matchId_fkey" FOREIGN KEY ("matchId") REFERENCES "game_matches"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "minigame_results" ADD CONSTRAINT "minigame_results_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_achievements" ADD CONSTRAINT "user_achievements_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
