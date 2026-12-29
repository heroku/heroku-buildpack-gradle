#!/usr/bin/env bash

# This is technically redundant, since all consumers of this lib will have enabled these,
# however, it helps Shellcheck realise the options under which these functions will run.
set -euo pipefail

# Exports configuration variables of a buildpacks ENV_DIR to environment variables.
#
# Only configuration variables which names pass the positive pattern and don't match the negative pattern
# will be exported.
#
# Usage:
# ```
# util::export_env_dir "./env" "." "JAVA_OPTS|JAVA_TOOL_OPTIONS"
# ```
function util::export_env_dir() {
	local env_directory="${1}"
	local positive_pattern="${2:-"."}"
	local negative_pattern="^(PATH|GIT_DIR|CPATH|CPPATH|LD_PRELOAD|LIBRARY_PATH${3:+"|"}${3})$"

	for env_file in "${env_directory}"/*; do
		if [[ -f "${env_file}" ]]; then
			local env_name
			env_name="$(basename "${env_file}")"

			if [[ "${env_name}" =~ ${positive_pattern} ]] && ! [[ "${env_name}" =~ ${negative_pattern} ]]; then
				export "${env_name}=$(cat "${env_file}")"
			fi
		fi
	done
}

# Legacy function name for compatibility with buildpack-stdlib
#
# Usage:
# ```
# export_env "${ENV_DIR}" "." "JAVA_OPTS|JAVA_TOOL_OPTIONS"
# ```
function export_env() {
	util::export_env_dir "${1}" "${2}" "${3}"
}

# Copies a subdirectory from source to destination, replacing any existing content.
#
# Usage:
# ```
# util::cache_copy ".gradle/wrapper" "${CACHE_DIR}" "${BUILD_DIR}"
# ```
function util::cache_copy() {
	local subdirectory="${1}"
	local source_directory="${2}"
	local destination_directory="${3}"

	local destination_path="${destination_directory}/${subdirectory}"
	local source_path="${source_directory}/${subdirectory}"

	rm -rf "${destination_path:?}"

	if [[ -d "${source_path}" ]]; then
		mkdir -p "${destination_path}"
		cp -pr "${source_path}"/. "${destination_path}"
	fi
}

# Returns the current time in milliseconds since epoch.
#
# Usage:
# ```
# timestamp=$(util::nowms)
# ```
function util::nowms() {
	date +%s%3N
}

# The Wrapper reads retries from its own properties file before Gradle starts.
# Scope the change to the first invocation (which populates the distribution
# cache) and restore the app's file even if the download or daemon startup fails.
function util::start_gradle_daemon() (
	cd "${1}" || exit 1

	local properties="gradle/wrapper/gradle-wrapper.properties"
	if [[ "${GRADLE_WRAPPER_RETRIES:-}" != "false" && -f "${properties}" && -w "${properties}" && ! -L "${properties}" ]]; then
		# Gradle 9.5 generates retries=0. Keep app-specific retry counts and
		# backoff settings. Earlier Wrapper JARs ignore the unknown property.
		local retries
		retries=$(grep -E '^[[:space:]]*retries([[:space:]:=]|$)' "${properties}" | tail -n 1 || true)
		if [[ -z "${retries}" || "${retries}" =~ ^[[:space:]]*retries[[:space:]]*[:=]?[[:space:]]*0[[:space:]]*$ ]]; then
			local original
			original=$(mktemp) || exit 1
			cp -p "${properties}" "${original}" || exit 1
			trap 'mv "${original}" "${properties}"' EXIT
			# Java Properties uses the last occurrence of a key.
			printf '\nretries=3\n' >>"${properties}" || exit 1
		fi
	fi

	./gradlew heroku-start-gradle-daemon
)

# Legacy function name for compatibility with existing code
function cache_copy() {
	local rel_directory="${1}"
	local from_directory="${2}"
	local to_directory="${3}"
	util::cache_copy "${rel_directory}" "${from_directory}" "${to_directory}"
}
