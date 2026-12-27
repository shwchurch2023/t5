#!/bin/bash

# env > ~/.env

export BASE_PATH=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && cd .. && pwd )

source $BASE_PATH/bin/common-utils.sh

cd $BASE_PATH

echo -e "\033[0;32mDeploying updates to GitHub...\033[0m"

publicFolder=$1
toGitUsername=$2
startYear=$3
endYear=$4
findAndReplace_base_step=$5

if [[ -z "$endYear" || "$endYear" =~ "^2" ]]; then
	echo "[ERROR] Parameters are invalide. publicFolder:${publicFolder} toGitUsername=${toGitUsername} startYear=${startYear} endYear=${endYear}"
	exit 1
fi

toGitRepoName=${toGitUsername}.github.io

echo "[INFO] Start moving uploads from $startYear to $endYear from $publicFolder to $toGitRepoName"

preparePublicationRepo "$toGitRepoName" "$toGitUsername" || exit 1

isSplitExecute=''

targetFolder=$BASE_PATH/${toGitRepoName}

splitFiles(){
	local dir=$1

	local sourcePath=$publicFolderAbs/$dir
	if [[ ! -d "$sourcePath" ]]; then

		echo "[INFO] $sourcePath is not found, skip. "
		return 0
	fi

	local targetFolder=$BASE_PATH/${toGitRepoName}
	local targetPath=$targetFolder/$dir
	echo "[INFO] Split file at path $sourcePath  to $targetPath "
	cd $BASE_PATH

	rmSafe "$targetPath" "github.io" "1" || return 1
	mkdir -p "$targetPath" || return 1
	
	cd "$sourcePath" || return 1
	find . -mindepth 1 -maxdepth 1 ! -name '.*' -exec mv -t "$targetPath" -- {} + || return 1
	cd - || return 1

	dir=$(echo "$dir" | sed  "s#/mnt/hugo/github/t5/shwchurch.*.github.io/##g")
	local mapping=(
		"s#https://$publicFolder/$dir#https://${toGitRepoName}/$dir#g"
		"s#https://${toGitRepoName}/$dir#/$dir#g"
		"s#/$dir#https://${toGitRepoName}/$dir#g"
		"s#https:https:#https:#g"
	)
	
	for i in "${mapping[@]}"
	do
		echo "[INFO] Replace mapping: $i"
		echo "$i" >> $filePathUrlMappingFilePath
		findAndReplace "$i"
		# find "${find_main_public_site_args}" -type f -name "*.html" -exec sed -i  "$i" {} \; 
	done
	# find . -type f -name "*.html" -exec sed -i  "" {} \;
	# # find . -type f -name "*.html" -exec sed -i  "s#/$dir#https://${toGitRepoName}/$dir#g" {} \;
	# find . -type f -name "*.html" -exec sed -i   {} \;
	# find . -type f -name "*.html" -exec sed -i   {} \;
	# find . -type f -name "*.html" -exec sed -i   {} \;
	
	cd "$targetFolder" || return 1
	local asset
	local -a shared_assets=()
	for asset in index.html 404.html config.yaml images js scss; do
		if [[ -e "$publicFolderAbs/$asset" ]]; then
			shared_assets+=("$publicFolderAbs/$asset")
		fi
	done
	if (( ${#shared_assets[@]} > 0 )); then
		rsync -a --exclude='.git/' "${shared_assets[@]}" ./ || return 1
	fi
	gitCommitByBulk "$dir" "$toGitUsername" true || return 1
	if [[ "$(git config --bool core.sparseCheckout)" == true ]]; then
		git sparse-checkout reapply || return 1
	fi
	isSplitExecute='1'
}

# Commit changes.
# Add changes to git.


for i in $(seq "$startYear" "$endYear")
do
	#git reset "$i/"
	findAndReplace_base_step=$((findAndReplace_base_step + 2))
	if [[ "$(shouldExecuteStep ${findAndReplace_base_step} DeploySplitFiles_wp-content_uploads_$i)" = "true" ]];then
		splitFiles "wp-content/uploads/$i" || exit 1
	else
		isSplitExecute=1
	fi
	
done
#waitGitComplete

if [[ -z "$isSplitExecute" ]];then 
	exit 3
fi

# Come Back up to the Project Root
cd $BASE_PATH/
