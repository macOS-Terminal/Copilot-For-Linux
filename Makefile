.PHONY: install uninstall chromium check

install:
	./install.sh

uninstall:
	./uninstall.sh

chromium:
	./fetch-chromium.sh

check:
	bash -n copilot-for-linux.sh
	bash -n install.sh
	bash -n uninstall.sh
	bash -n fetch-chromium.sh
