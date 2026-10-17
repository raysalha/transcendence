export interface BoardSpace {
  id: number;
  x: number;
  y: number;
  type: string;
  next: number[];
}

export class Board {
  readonly spaces: BoardSpace[];

  constructor(spaces: BoardSpace[]) {
    this.spaces = spaces;
  }

  getSpace(id: number): BoardSpace | undefined {
    return this.spaces.find((space) => space.id === id);
  }
}
