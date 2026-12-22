#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Script: create-mobmess-nucmer-env.sh
# Purpose: Reproducibly create (or update) the `mobmess-nucmer-pipeline` conda
#          environment with editable ../PlasX and ./ (MobMess), and install
#          wrapper scripts in the environment's bin/ directory so `mobmess`
#          invokes the local ../mummer build (nucmer, delta-filter, etc.).
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_NAME="mobmess-nucmer-pipeline"
ENV_FILE="${SCRIPT_DIR}/environment-nucmer-pipeline.yml"
PLASX_DIR="$(readlink -f "${SCRIPT_DIR}/../PlasX")"
MUMMER_DIR="$(readlink -f "${SCRIPT_DIR}/../mummer")"
MUMMER_BRANCH="${MUMMER_BRANCH:-scaled-perf-improvements-with-progress-tracker}"
BUILD_JOBS="${BUILD_JOBS:-$(nproc)}"

if [ ! -f "${ENV_FILE}" ]; then
    echo "ERROR: Environment file not found: ${ENV_FILE}" >&2
    exit 1
fi
if [ ! -d "${PLASX_DIR}" ]; then
    echo "ERROR: ../PlasX directory not found at: ${PLASX_DIR}" >&2
    exit 1
fi
if [ ! -d "${MUMMER_DIR}" ]; then
    echo "ERROR: ../mummer directory not found at: ${MUMMER_DIR}" >&2
    exit 1
fi

echo "[INFO] Ensuring ${MUMMER_DIR} is on branch '${MUMMER_BRANCH}'..."
CURRENT_BRANCH="$(git -C "${MUMMER_DIR}" rev-parse --abbrev-ref HEAD)"
if [ "${CURRENT_BRANCH}" != "${MUMMER_BRANCH}" ]; then
    git -C "${MUMMER_DIR}" checkout "${MUMMER_BRANCH}"
fi

echo "[INFO] Building nucmer in ${MUMMER_DIR} (${BUILD_JOBS} jobs)..."
(
    cd "${MUMMER_DIR}"
    if [ ! -x "./configure" ]; then
        autoreconf -fi
    fi
    if [ ! -f "./Makefile" ]; then
        ./configure
    fi
    make -j"${BUILD_JOBS}"
)

if [ ! -x "${MUMMER_DIR}/nucmer" ] || [ ! -x "${MUMMER_DIR}/delta-filter" ]; then
    echo "ERROR: Built ../mummer binaries (nucmer, delta-filter) not found in: ${MUMMER_DIR}" >&2
    exit 1
fi

SOLVER="conda"
if command -v mamba >/dev/null 2>&1; then
    SOLVER="mamba"
fi

# Find existing env prefix if already created
get_env_prefix() {
    conda env list | awk -v name="${ENV_NAME}" '$1 == name { print $NF; exit }'
}

ENV_PREFIX="$(get_env_prefix)"

if [ -n "${ENV_PREFIX}" ] && [ -d "${ENV_PREFIX}" ]; then
    echo "[INFO] Updating existing conda environment '${ENV_NAME}' at ${ENV_PREFIX}..."
    if [ "${SOLVER}" = "mamba" ]; then
        mamba env update -y -n "${ENV_NAME}" -f "${ENV_FILE}"
    else
        conda env update -n "${ENV_NAME}" -f "${ENV_FILE}"
    fi
else
    echo "[INFO] Creating conda environment '${ENV_NAME}' from ${ENV_FILE}..."
    if [ "${SOLVER}" = "mamba" ]; then
        mamba env create -y -f "${ENV_FILE}"
    else
        conda env create -f "${ENV_FILE}"
    fi
    ENV_PREFIX="$(get_env_prefix)"
fi

if [ -z "${ENV_PREFIX}" ] || [ ! -d "${ENV_PREFIX}/bin" ]; then
    echo "ERROR: Failed to locate bin/ for environment '${ENV_NAME}'" >&2
    exit 1
fi

# Install lightweight exec wrappers in $ENV_PREFIX/bin for ../mummer tools.
# Using exec wrappers rather than symlinks/copies keeps ../mummer's libtool
# wrapper scripts executing inside their build directory and automatically
# picks up any future `make` rebuilds in ../mummer.
echo "[INFO] Installing ../mummer wrappers into ${ENV_PREFIX}/bin..."
for tool in nucmer delta-filter show-coords dnadiff mummer; do
    if [ -x "${MUMMER_DIR}/${tool}" ]; then
        wrapper="${ENV_PREFIX}/bin/${tool}"
        cat > "${wrapper}" <<EOF
#!/usr/bin/env bash
exec "${MUMMER_DIR}/${tool}" "\$@"
EOF
        chmod +x "${wrapper}"
        echo "  - ${wrapper} -> ${MUMMER_DIR}/${tool}"
    fi
done

echo ""
echo "[INFO] Verifying installation..."
conda run -n "${ENV_NAME}" python -c "import mobmess, plasx; print('mobmess:', mobmess.__file__); print('plasx:', plasx.__file__)"
echo "nucmer path:    $(conda run -n "${ENV_NAME}" which nucmer)"
echo "nucmer version: $(conda run -n "${ENV_NAME}" nucmer --version)"
echo "delta-filter:   $(conda run -n "${ENV_NAME}" which delta-filter)"

echo ""
echo "=================================================================="
echo " Environment '${ENV_NAME}' is ready!"
echo " Activate with:  conda activate ${ENV_NAME}"
echo "=================================================================="
