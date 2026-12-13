.PHONY: build test demo grafico serve clean

build:
	chmod +x bin/ara368
	./bin/ara368 --version

test: build
	./bin/ara368 test
	sh tests/testes.sh

demo: build
	./bin/ara368 demo

grafico: build
	./bin/ara368 grafico > assets/grafico.svg

serve: build
	./bin/ara368 serve

clean:
	rm -rf build
