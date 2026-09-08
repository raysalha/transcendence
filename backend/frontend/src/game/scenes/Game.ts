import * as Phaser from 'phaser';

type SpaceType = "blue" | "red";

interface MapSpace {
    id: number;
    x: number;
    y: number;
    type: SpaceType;
    next: number[];
}

interface GameMap {
    spaces: MapSpace[];
}

export class Game extends Phaser.Scene {

    private displayMap(map: GameMap) {
        const tileSize = 150;
        const offsetX = 250;
        const offsetY = 150;

        const graphics = this.add.graphics();

        graphics.lineStyle(20, 0xffffff);

        for (const space of map.spaces) {
            const x = offsetX + space.x * tileSize;
            const y = offsetY + space.y * tileSize;

            for (const nextId of space.next) {
                const nextSpace = map.spaces.find(
                    s => s.id === nextId
                );

                if (!nextSpace) {
                    continue;
                }

                const nextX = offsetX + nextSpace.x * tileSize;
                const nextY = offsetY + nextSpace.y * tileSize;

                graphics.moveTo(x, y);
                graphics.lineTo(nextX, nextY);
            }
        }

        graphics.strokePath();

        for (const space of map.spaces) {
            const x = offsetX + space.x * tileSize;
            const y = offsetY + space.y * tileSize;

            let color = 0x3498db;

            if (space.type === "red") {
                color = 0xe74c3c;
            }

            const circle = this.add.circle(
                x,
                y,
                35,
                color
            );

            circle.setStrokeStyle(5, 0xffffff);

            this.add.text(
                x,
                y,
                space.id.toString(),
                {
                    fontSize: "20px",
                    color: "#ffffff"
                }
            ).setOrigin(0.5);
        }
    }

    private async loadMap() {
        const response = await fetch("/map.json");

        const map: GameMap = await response.json();

        this.displayMap(map);
    }

    constructor() {
        super('Game');
    }

    preload() {

    }

    update() {

    }

    create() {
        this.loadMap();

    }
}
