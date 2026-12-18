#!/bin/bash

# env > ~/.env (then remove line with % symbol)
export BASE_PATH=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && cd .. && pwd )

echo "[$0] Sync start: $(date)"
start_seconds1=$(date +%s)

source $BASE_PATH/bin/common-utils.sh

cd $BASE_PATH

SYNC_INSTANCE_ID="${1:-${HUGO_SYNC_RUN_ID:-manual-${start_seconds1}-${RANDOM}}}"
export SYNC_INSTANCE_ID
SYNC_INSTANCE_STATE_FILE=/tmp/t5_sync_instance_state
echo "[$0] Run ID: ${SYNC_INSTANCE_ID}"

register_sync_instance(){
	local existing_id=""
	local existing_pid=""
	if [[ -f "${SYNC_INSTANCE_STATE_FILE}" ]]; then
		local IFS=":"
		read -r existing_id existing_pid < "${SYNC_INSTANCE_STATE_FILE}"
		if [[ -n "${existing_pid}" ]] && kill -0 "${existing_pid}" 2>/dev/null; then
			if [[ "${existing_id}" != "${SYNC_INSTANCE_ID}" ]]; then
				echo "[$0] Another sync instance (ID ${existing_id}, PID ${existing_pid}) is running. Exit current invocation."
				exit 0
			fi
		fi
	fi

	printf "%s:%s\n" "${SYNC_INSTANCE_ID}" "$$" > "${SYNC_INSTANCE_STATE_FILE}"
}

cleanup_sync_instance(){
	if [[ -f "${SYNC_INSTANCE_STATE_FILE}" ]]; then
		local recorded_id=""
		local recorded_pid=""
		local IFS=":"
		read -r recorded_id recorded_pid < "${SYNC_INSTANCE_STATE_FILE}"
		if [[ "${recorded_id}" = "${SYNC_INSTANCE_ID}" && "${recorded_pid}" = "$$" ]]; then
			rm -f "${SYNC_INSTANCE_STATE_FILE}"
		fi
	fi
}

trap cleanup_sync_instance EXIT
register_sync_instance

lock_file main_entry_sync

git config --global core.quotePath false

source_website=https://t5.shwchurch.org/

syncStartEmailSent=0

sendSyncNotification(){
	local subject="$1"
	local body="${2:-$1}"
	if ${BASE_PATH}/bin/mail.sh "shwchurch3@gmail.com" "${subject}" "${body}"; then
		recordWeeklyEmailSent "${subject}"
	else
		echo "[WARN] Failed to send email with subject '${subject}'"
	fi
}

sendSyncStartEmail(){
	if [[ "${syncStartEmailSent}" = "1" ]]; then
		return
	fi
	local reason="${1:-}"
	local timestamp
	timestamp=$(date '+%Y-%m-%d %H:%M:%S %Z')
	local subject="Start to sync at ${timestamp}"
	local body="${subject}"
	if [[ -n "${reason}" ]]; then
		subject="${subject} - ${reason}"
		body="${body}\nReason: ${reason}"
	fi
	sendSyncNotification "${subject}" "${body}"
	syncStartEmailSent=1
}

currentWeekToken(){
	date +%G-%V
}

recordWeeklyEmailSent(){
	if [[ -z "${weeklyEmailStateFile}" ]]; then
		return
	fi
	local week_token
	week_token=$(currentWeekToken)
	local timestamp
	timestamp=$(date '+%Y-%m-%d %H:%M:%S %Z')
	mkdir -p "$(dirname "${weeklyEmailStateFile}")"
	printf "%s %s\n" "${week_token}" "${timestamp}" > "${weeklyEmailStateFile}"
}

hasSentEmailThisWeek(){
	if [[ -z "${weeklyEmailStateFile}" || ! -f "${weeklyEmailStateFile}" ]]; then
		return 1
	fi
	local recorded_week=""
	read -r recorded_week _ < "${weeklyEmailStateFile}"
	if [[ -z "${recorded_week}" ]]; then
		return 1
	fi
	[[ "${recorded_week}" = "$(currentWeekToken)" ]]
}

ensureWeeklyHeartbeatEmail(){
	local dow
	dow=$(date +%u)
	if [[ "${dow}" -ne 6 ]]; then
		return
	fi
	if hasSentEmailThisWeek; then
		echo "[INFO] Weekly email already sent for week $(currentWeekToken); skip heartbeat"
		return
	fi
	local timestamp
	timestamp=$(date '+%Y-%m-%d %H:%M:%S %Z')
	sendSyncNotification \
		"Weekly Hugo sync heartbeat - ${timestamp}" \
		"Heartbeat notification sent because no other sync emails were sent during ISO week $(currentWeekToken)."
}

echo "[INFO] You could run deploy.sh if you just want to debug it. Normally, sync.sh doesn't have issue, but only deploy with hugo --minify"
echo -ne "[INFO] You have 15s to cancel me\n\n"

log=/mnt/hugo/github/sync.log
hugo_generate_log=/mnt/hugo/github/hugo_generate.log
logDeployManual=/mnt/hugo/github/deploy-manual.log
logDeployEssentialManual=/mnt/hugo/github/deploy-essential-manual.log
echo  "(cd /mnt/hugo; sudo -u hugo zsh -c '/mnt/hugo/github/t5/bin/deploy.sh > ${log} 2>&1' &); tail -f ${log}"
echo  "(cd /mnt/hugo; /mnt/hugo/github/t5/bin/deploy.sh > ${logDeployManual} 2>&1 &); tail -f ${logDeployManual}"
echo  "(cd /mnt/hugo; (source /mnt/hugo/github/t5/bin/common-utils.sh; commitEssentialAndUpdateManualStart) > ${logDeployEssentialManual} 2>&1 &); tail -f ${logDeployEssentialManual}"

echo -ne "\n\n"
sleep 15

date

cd $BASE_PATH

#protectedMp3FromDeletedRequiredInMarkdownFileNamePattern=2019
protectedMp3FromDeletedRequiredInMarkdownFileNamePattern="\.\/(2019|202|203|204).{0,1}-"

tmpPathPrefix=/mnt/hugo/tmp/
pendingDeployFile="${tmpPathPrefix}/t5-deploy-pending"
weeklyEmailStateFile="${WEEKLY_EMAIL_STATE_FILE:-${tmpPathPrefix}/t5-weekly-email.state}"
ensureWeeklyHeartbeatEmail
hugoExportedPath=${tmpPathPrefix}/wp-hugo-delta-processing

githubHugoPath=/mnt/hugo/github/t5/
# githubHugoThemePath=/mnt/hugo/github/t5/themes/hugo-theme-shwchurch
githubHugoThemePath=${themeFolder}

wodrePressHugoExportPath=/mnt/data/shwchurch/web/wp-content/plugins/wordpress-to-hugo-exporter
ls -la $wodrePressHugoExportPath

incrementalSyncEnabled=0
case "${HUGO_SYNC_INCREMENTAL}" in
	1|true|TRUE|yes|YES)
		incrementalSyncEnabled=1
		;;
esac

if [[ "${incrementalSyncEnabled}" -eq 1 ]]; then
	echo "[INFO] HUGO_SYNC_INCREMENTAL enabled - incremental Wordpress export requested"
else
	echo "[INFO] Full Wordpress export (HUGO_SYNC_INCREMENTAL not set)"
fi

if [[ "${incrementalSyncEnabled}" -eq 1 && ! -d "${tmpPathPrefix}/hugo-export-files" ]]; then
	echo "[WARN] Incremental sync requested but ${tmpPathPrefix}/hugo-export-files is missing. Fallback to full export."
	incrementalSyncEnabled=0
fi
stopSyncIfRequested(){
	local step_label=$1
	if shouldStopAfterStep "${findAndReplace_base_step}" "${step_label}"; then
		echo "[$0] Stop requested after step ${findAndReplace_base_step}. Exit sync.sh"
		local step_id="${findAndReplace_base_step:-unknown}"
		unlock_file main_entry_sync
		executeStepAllDone "success" "Stop requested after step ${step_label} (ID ${step_id})"
		exit 0
	fi
}

echo  "(cd /mnt/hugo; sudo -u hugo zsh -c '/mnt/hugo/github/t5/bin/sync.sh > ${log} 2>&1 ' &); tail -f ${log}"

findAndReplace_base_step=40
stopSyncIfRequested "update_repos"

if [[ "$(shouldExecuteStep ${findAndReplace_base_step} update_repos )" = "true" ]];then
	if ! git -C "$githubHugoPath" -c submodule.recurse=false pull --ff-only origin main; then
		unlock_file main_entry_sync
		executeStepAllDone "error" "Unable to update the Hugo source checkout"
		exit 1
	fi
	if ! git -C "$githubHugoPath" submodule update --init --recursive -- \
		"${githubHugoThemePath#"${githubHugoPath}"}" wordpress-to-hugo-exporter; then
		unlock_file main_entry_sync
		executeStepAllDone "error" "Unable to update the Hugo build dependencies"
		exit 1
	fi
fi

findAndReplace_base_step=$((findAndReplace_base_step + 10))
stopSyncIfRequested "cleanup_hugo_export_path"
if [[ "$(shouldExecuteStep ${findAndReplace_base_step} cleanup_hugo_export_path )" = "true" ]];then

	echo "[INFO] Cleanup ${hugoExportedPath}"
	mkdir -p "${hugoExportedPath}"
	if [[ ! -z "$hugoExportedPath" && -d "${hugoExportedPath}" ]]; then
		rmSafe "${hugoExportedPath}" "wp-hugo-delta-processing"
	else
		echo "[ERROR] Hugo Export Path ${hugoExportedPath} is invalid"
		unlock_file main_entry_sync
		executeStepAllDone "error" "Invalid Hugo export path ${hugoExportedPath}"
		exit 1
	fi

	exporterSource="${BASE_PATH}/wordpress-to-hugo-exporter"
	if [[ ! -d "${exporterSource}" ]]; then
		echo "[ERROR] Exporter submodule is missing at ${exporterSource}"
		unlock_file main_entry_sync
		executeStepAllDone "error" "Exporter submodule missing at ${exporterSource}"
		exit 1
	fi

	# echo "[INFO] Updating exporter submodule at ${exporterSource}"
	# (
	# 	cd "${exporterSource}" && \
	# 	git pull --ff-only
	# )
	# if [[ "$?" -ne 0 ]]; then
	# 	echo "[WARN] Unable to update exporter submodule; continuing with current version"
	# fi

	if [[ -w "${wodrePressHugoExportPath%/*}" &&
		( ! -d "$wodrePressHugoExportPath" || -w "$wodrePressHugoExportPath" ) ]]; then
		echo "[INFO] Refresh ${wodrePressHugoExportPath} with exporter submodule"
		if ! mkdir -p "$wodrePressHugoExportPath" ||
			! rsync -a --delete --exclude='.git' "${exporterSource}/" "${wodrePressHugoExportPath}/"; then
			unlock_file main_entry_sync
			executeStepAllDone "error" "Unable to refresh the WordPress exporter"
			exit 1
		fi
	else
		echo "[INFO] Using the installed WordPress exporter at $wodrePressHugoExportPath"
	fi

	echo "[INFO] Generating Markdown files from Wordpress "
	if ! cd "$wodrePressHugoExportPath" || [[ ! -r hugo-export-cli.php ]]; then
		unlock_file main_entry_sync
		executeStepAllDone "error" "Unable to read the installed WordPress exporter"
		exit 1
	fi

	date1=$(date +%s)

	ls ${tmpPathPrefix}

	if [[ "${incrementalSyncEnabled}" -eq 1 ]]; then
		echo "[INFO] Preserving ${tmpPathPrefix}/hugo-export-files for incremental export"
	else
		rm -f "${tmpPathPrefix}/wp-hugo.zip"
		rm -rf ${tmpPathPrefix}/wp-hugo*
		if [[ -d "${tmpPathPrefix}/hugo-export-files" ]]; then
			rmSafe "${tmpPathPrefix}/hugo-export-files" "hugo-export-files"
		fi
	fi

	ls ${tmpPathPrefix}

	echo "php hugo-export-cli.php ${tmpPathPrefix} --no-zip"


	watch_pid=""
	if [[ -d "${tmpPathPrefix}" ]]; then
		echo "[INFO] Starting periodic ls logging for ${tmpPathPrefix} after 120 seconds (append-only)"
		(
			sleep 120
			while [[ -d "${tmpPathPrefix}" ]]; do
				echo "[INFO][watch] $(date '+%Y-%m-%d %H:%M:%S') contents of ${tmpPathPrefix}:"
				ls -la "${tmpPathPrefix}"
				sleep 300
			done
			echo "[INFO][watch] ${tmpPathPrefix} no longer available; stopping periodic ls logging"
		) &
		watch_pid=$!
	else
		echo "[WARN] Skip watch logging because ${tmpPathPrefix} is not available"
	fi

	php_cmd=(php hugo-export-cli.php "${tmpPathPrefix}" --no-zip)
	if [[ "${incrementalSyncEnabled}" -eq 1 ]]; then
		php_cmd+=(--incremental)
	fi
	incremental_no_change_exit_code=3 # Keep in sync with wordpress-to-hugo-exporter/hugo-export-cli.php
	deployWasPending=0
	if [[ -f "$pendingDeployFile" ]]; then
		deployWasPending=1
	fi
	if ! touch "$pendingDeployFile"; then
		unlock_file main_entry_sync
		executeStepAllDone "error" "Unable to record the pending Hugo deployment"
		exit 1
	fi
	"${php_cmd[@]}" &
	php_pid=$!
	echo "[INFO] hugo-export-cli.php started with PID ${php_pid}"
	if command -v ps >/dev/null 2>&1; then
		if ! ps -p "${php_pid}" -o pid,ppid,%cpu,%mem,etime,command; then
			echo "[WARN] Unable to show process info for PID ${php_pid}"
		fi
	else
		echo "[WARN] 'ps' command not available; cannot display process info"
	fi
	wait "${php_pid}"
	php_status=$?

	if [[ -n "${watch_pid}" ]]; then
		echo "[INFO] Stopping background watch process ${watch_pid}"
		kill "${watch_pid}" >/dev/null 2>&1 || true
		wait "${watch_pid}" 2>/dev/null || true
		watch_pid=""
	fi

	if [[ "${incrementalSyncEnabled}" -eq 1 && "${php_status}" -eq "${incremental_no_change_exit_code}" ]]; then
		if [[ "$deployWasPending" -eq 0 ]]; then
			rm -f "$pendingDeployFile"
			no_change_reason="WordPress incremental export found no updates and no deployment is pending"
			echo "[INFO] ${no_change_reason}"
			unlock_file main_entry_sync
			executeStepAllDone "success" "${no_change_reason}"
			exit 0
		fi
		echo "[INFO] Retrying the pending deployment from the WordPress export cache"
	elif [[ ${php_status} -ne 0 ]]; then
		echo "[ERROR] hugo-export-cli.php exited with status ${php_status}"
		sendSyncNotification \
			"Hugo sync failed - hugo-export-cli.php exit ${php_status}" \
			"hugo-export-cli.php exited with status ${php_status}. Inspect logs on the sync host for details."
		unlock_file main_entry_sync
		executeStepAllDone "error" "WordPress export failed with status ${php_status}"
		exit "${php_status}"
	else
		sendSyncStartEmail "Wordpress export completed successfully"
	fi

	cd ${tmpPathPrefix}
	echo "[INFO] Using folder-only export output"
	exportedFolder="hugo-export-files"
	if [[ ! -d "${exportedFolder}" ]]; then
		echo "[ERROR] Unable to locate exported directory (${exportedFolder}) in ${tmpPathPrefix}"
		unlock_file main_entry_sync
		executeStepAllDone "error" "Exported directory ${exportedFolder} missing in ${tmpPathPrefix}"
		exit 1
	fi
	rmSafe "${hugoExportedPath}" "wp-hugo-delta-processing"
	mkdir -p "${hugoExportedPath}"
	# Share immutable assets with the export cache. The build rewrites Markdown
	# in place, so those files need independent copies.
	if ! rsync -a --exclude='.git/' --exclude='*.md' \
		--link-dest="${tmpPathPrefix}${exportedFolder}" "${exportedFolder}/" "${hugoExportedPath}/" ||
		! rsync -a --exclude='.git/' --include='*/' --include='*.md' --exclude='*' \
		"${exportedFolder}/" "${hugoExportedPath}/"; then
		echo "[ERROR] Failed to copy exported files from ${exportedFolder} to ${hugoExportedPath}"
		unlock_file main_entry_sync
		executeStepAllDone "error" "Failed to copy exported files from ${exportedFolder} to ${hugoExportedPath}"
		exit 1
	fi
	
	date2=$(date +%s)

	echo "Time used $(time_diff_seconds $date1 $date2)"

fi

cd ${hugoExportedPath}

# echo "[INFO] Remove file more than ${fileSizeOfFilesToRemove} that is not required from ${protectedMp3FromDeletedRequiredInMarkdownFileNamePattern}"
postDir=${hugoExportedPath}/posts
uploadsDir=${hugoExportedPath}/wp-content/uploads/
cd ${postDir}
pwd
ls

if [[ ! -d "${postDir}" ]];then
	echo "[$postDir] doesn't exist; exit 1"
	sleep 10
fi
# allMp3RequiredDescriptor=uploaded-files-required.txt 
# allMp3Descriptor=uploaded-files.txt
# allMp3ToDeleteDescriptor=uploaded-files-to-delete.txt 

# grep -iRl "\.mp3" ./ | grep -E "${protectedMp3FromDeletedRequiredInMarkdownFileNamePattern}" | xargs cat | grep "/.*\.mp3>" | perl -pe "s|.*/(.*?\.mp3).*|\1|g"  > ${allMp3RequiredDescriptor}
# echo "" > ${uploadsDir}/${allMp3ToDeleteDescriptor}

# fileSizeOfFilesToRemove=+1M
cd ${uploadsDir}
pwd
ls

findAndReplace_base_step=$((findAndReplace_base_step + 10))
stopSyncIfRequested "copy_content"
if [[ "$(shouldExecuteStep ${findAndReplace_base_step} copy_content)" = "true" ]];then

	echo "[INFO] Delete other unnecessary files"

	rmSafe "./ftp/choir-mp3/" "choir-mp3" true
	date

	echo "[INFO] Copy all contents into Hugo folder for publishing"


	content_dir="${githubHugoPath}/content"
	if [[ -L "$content_dir" ]] ||
		! mkdir -p "$content_dir" ||
		! find "$content_dir" -mindepth 1 -maxdepth 1 ! -name '.*' -exec rm -rf -- {} + ||
		! rsync -a --exclude='.git/' --link-dest="$hugoExportedPath" "$hugoExportedPath/" "$content_dir/"; then
		unlock_file main_entry_sync
		executeStepAllDone "error" "Unable to populate the generated Hugo content"
		exit 1
	fi
	rmSafe "$hugoExportedPath" "wp-hugo-delta-processing" || exit 1

fi
date

echo "[INFO] Replace all special chars in Markdown Title"

cd ${githubHugoPath}/content/posts
pwd
ls

declare -a SpecialCharsInTitle=(
        '@::＠'
)


for SpecialChar in "${SpecialCharsInTitle[@]}"; do
		KEY="${SpecialChar%%::*}"
		VALUE="${SpecialChar##*::}"
		pattern="s#${KEY}#${VALUE}#g"
		findAndReplace_base_step=$((findAndReplace_base_step + 1))
		stopSyncIfRequested "replace_chars"
		if [[ "$(shouldExecuteStep ${findAndReplace_base_step} replace_chars )" = "true" ]];then
			findAndReplace "${pattern}" "." "*.md"
		fi
		# find . "${find_not_hidden_args}" -type f -name "*.md" -exec sed -i "${pattern}" {} \;
done


# echo "[INFO] Download signal"
# cd ${githubHugoPath}/content/wp-content/uploads/
# curl https://apkpure.com/signal-private-messenger/org.thoughtcrime.securesms/download?from=details  | sed -n 's/.*download_link.*href\=\"\(.*\)\".*/\1/p' | xargs curl -o signal.latest.apk -L 

cd "${githubHugoPath}/bin/" || exit 1
echo "[INFO] Deploy and publish to github pages"


./deploy.sh

exit_code_deploy=$?
end_seconds2=$(date +%s)

# standard sh integer arithmetics
time_delta=$((end_seconds2 - start_seconds1 ))

echo "[$0] Sync End: $(date), took $time_delta seconds"

completion_status="success"
completion_reason="deploy.sh completed successfully"
if [[ "$exit_code_deploy" != 0 ]];then
	completion_status="error"
	completion_reason="deploy.sh exited with code ${exit_code_deploy}"
elif [[ ! "${HUGO_SYNC_DEPLOY_END_STEP:-}" =~ ^[0-9]+$ ]] ||
	(( 10#${HUGO_SYNC_DEPLOY_END_STEP} >= 300 )); then
	rm -f "$pendingDeployFile"
fi

unlock_file main_entry_sync
executeStepAllDone "${completion_status}" "${completion_reason}" "$time_delta"
exit "$exit_code_deploy"
