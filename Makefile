# Early Warning Credit Risk & EMI Stress Prediction - z/OS + ML
# `make install` once, then `make dev` and open http://localhost:3000

PY      := .venv/bin/python
UVICORN := .venv/bin/uvicorn
OLD     := earlier_python_implementation

.PHONY: installer jcl test install dev api web tui login login-ssh test-earlier clean

installer:          ## Mainframe-native: pack everything into build/EWSINST.jcl (plain sh, no Python)
	sh tools/mkinstall.sh

jcl:                ## Developer: regenerate JCL + ISPF skeletons from tools/jcltpl
	python3 tools/jclgen.py

test:               ## Static checks of the mainframe-native sources (needs only pytest)
	python3 -m pytest -q tests

# ---------------------------------------------------------------------------
# Earlier Python implementation (off-host: z/OSMF client, FastAPI, Next.js,
# Python TUI). Everything lives in earlier_python_implementation/.
# ---------------------------------------------------------------------------
install:            ## Python venv + dashboard packages
	python3 -m venv .venv
	$(PY) -m pip install -q --upgrade pip
	$(PY) -m pip install -q -r $(OLD)/ml/requirements.txt
	cd $(OLD)/dashboard && npm install --no-audit --no-fund

dev:                ## Start backend (:8000) and dashboard (:3000) together
	@echo "Backend  http://127.0.0.1:8000/docs"
	@echo "Dashboard http://localhost:3000"
	@trap 'kill 0' INT TERM EXIT; \
	cd $(OLD) && ../$(UVICORN) api.main:app --host 127.0.0.1 --port 8000 & \
	cd $(OLD)/dashboard && NEXT_TELEMETRY_DISABLED=1 npx next dev -p 3000

api:                ## Backend only
	cd $(OLD) && ../$(UVICORN) api.main:app --host 127.0.0.1 --port 8000 --reload

web:                ## Dashboard only
	cd $(OLD)/dashboard && NEXT_TELEMETRY_DISABLED=1 npx next dev -p 3000

tui:                ## Python operator console (replaced by the ISPF application)
	cd $(OLD) && ../$(PY) -m tui

login:              ## Store z/OS host, user ID and password (password goes to the OS keyring)
	cd $(OLD) && ../$(PY) -m pipeline.zosconf login

login-ssh:          ## Trust the z/OS SSH host key and install the EWS agent on USS
	cd $(OLD) && ../$(PY) -m pipeline.uss trust
	cd $(OLD) && ../$(PY) -m pipeline.uss install

test-earlier:       ## Unit tests of the earlier Python implementation (+ golden test if a batch run exists)
	cd $(OLD) && ../$(PY) -m pytest -q tests

clean:              ## Remove local run data of the earlier implementation (not the mainframe data sets)
	rm -rf $(OLD)/data/runs $(OLD)/data/ews.sqlite* $(OLD)/dashboard/.next
