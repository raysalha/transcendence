up:
	docker compose up

run:
	docker compose up --build

re:
	docker compose build --no-cache
	docker compose up

stop:
	docker compose down

clean:
	docker compose down -v
