import { readFileSync } from "node:fs";
import { Board, type BoardSpace } from "./board.js";

const map = JSON.parse(
  readFileSync("maps/map1.json", "utf-8")
) as {
  spaces: BoardSpace[];
};

export const board = new Board(map.spaces);
