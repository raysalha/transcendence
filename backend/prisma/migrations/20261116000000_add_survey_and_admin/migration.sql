-- AlterTable
ALTER TABLE "users"
ADD COLUMN "isAdmin" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN "surveyCompleted" BOOLEAN NOT NULL DEFAULT false,
ADD COLUMN "marioPartyFamiliarity" TEXT,
ADD COLUMN "is42Student" BOOLEAN,
ADD COLUMN "intraUsername" TEXT;
