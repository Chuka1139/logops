.PHONY: build up check report deploy

build:
	docker compose build

up:
	docker compose up -d

check:
	./check.sh

report:
	./analyze.sh -log data/logs/access.log --top 10 --out out

deploy:
	./deploy.sh
