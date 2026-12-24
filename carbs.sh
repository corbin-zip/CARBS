#!/bin/sh

# Corbin's Auto Rice Boostrapping Script (CARBS)
# forked from Luke Smith <luke@lukesmith.xyz>
# License: GNU GPLv3

### OPTIONS AND VARIABLES ###

dotfilesrepo="https://github.com/corbin-zip/dotfiles.git"
privdotfilesrepo=""
progsfile="https://raw.githubusercontent.com/corbin-zip/CARBS/master/progs.csv"
aurhelper="yay"
repobranch="master"
export TERM=ansi

rssurls="https://lukesmith.xyz/rss.xml
https://videos.lukesmith.xyz/feeds/videos.xml?videoChannelId=2 \"~Luke Smith (Videos)\"
https://www.youtube.com/feeds/videos.xml?channel_id=UC2eYFnH61tmytImy1mTYvhA \"~Luke Smith (YouTube)\"
https://lindypress.net/rss
https://notrelated.xyz/rss
https://landchad.net/rss.xml
https://based.cooking/index.xml
https://artixlinux.org/feed.php \"tech\"
https://www.archlinux.org/feeds/news/ \"tech\"
https://github.com/LukeSmithxyz/voidrice/commits/master.atom \"~LARBS dotfiles repo\""

while getopts ":r:s:p:a:t" o; do case "${o}" in
	r) dotfilesrepo=${OPTARG} ;;
	s) privdotfilesrepo=${OPTARG} ;;
	p) progsfile=${OPTARG} ;;
	a) aurhelper=${OPTARG} ;;
	t) testmode=1 ;;
	*) printf "Invalid option: -%s\\n" "${OPTARG}" && exit 1 ;;
esac done

### FUNCTIONS ###

installpkg() {
	pacman --noconfirm --needed -S "$1" >/dev/null 2>&1
}

error() {
	# Log to stderr and exit with failure.
	printf "%s\n" "$1" >&2
	exit 1
}

welcomemsg() {
	whiptail --title "Welcome!" \
		--msgbox "Welcome to Corbin's Auto-Rice Bootstrapping Script!\\n\\nThis script will automatically install a fully-featured Linux desktop, which I use as my main machine.\\n\\n-Corbin" 10 60

	whiptail --title "Important Note!" --yes-button "All ready!" \
		--no-button "Return..." \
		--yesno "Be sure the computer you are using has current pacman updates and refreshed Arch keyrings.\\n\\nIf it does not, the installation of some programs might fail." 8 70
}

getuserandpass() {
	# Prompts user for new username and password.
	name=$(whiptail --inputbox "First, please enter a name for the user account." 10 60 3>&1 1>&2 2>&3 3>&1) || exit 1
	while ! echo "$name" | grep -q "^[a-z_][a-z0-9_-]*$"; do
		name=$(whiptail --nocancel --inputbox "Username not valid. Give a username beginning with a letter, with only lowercase letters, - or _." 10 60 3>&1 1>&2 2>&3 3>&1)
	done
	pass1=$(whiptail --nocancel --passwordbox "Enter a password for that user." 10 60 3>&1 1>&2 2>&3 3>&1)
	pass2=$(whiptail --nocancel --passwordbox "Retype password." 10 60 3>&1 1>&2 2>&3 3>&1)
	while ! [ "$pass1" = "$pass2" ]; do
		unset pass2
		pass1=$(whiptail --nocancel --passwordbox "Passwords do not match.\\n\\nEnter password again." 10 60 3>&1 1>&2 2>&3 3>&1)
		pass2=$(whiptail --nocancel --passwordbox "Retype password." 10 60 3>&1 1>&2 2>&3 3>&1)
	done
}

usercheck() {
	! { id -u "$name" >/dev/null 2>&1; } ||
		whiptail --title "WARNING" --yes-button "CONTINUE" \
			--no-button "No wait..." \
			--yesno "The user \`$name\` already exists on this system. CARBS can install for a user already existing, but it will OVERWRITE any conflicting settings/dotfiles on the user account.\\n\\nCARBS will NOT overwrite your user files, documents, videos, etc., so don't worry about that, but only click <CONTINUE> if you don't mind your settings being overwritten.\\n\\nNote also that CARBS will change $name's password to the one you just gave." 14 70
}

preinstallmsg() {
	whiptail --title "Let's get this party started!" --yes-button "Let's go!" \
		--no-button "No, nevermind!" \
		--yesno "The rest of the installation will now be totally automated, so you can sit back and relax.\\n\\nIt will take some time, but when done, you can relax even more with your complete system.\\n\\nNow just press <Let's go!> and the system will begin installation!" 13 60 || {
		clear
		exit 1
	}
}

adduserandpass() {
	# Adds user `$name` with password $pass1.
	whiptail --infobox "Adding user \"$name\"..." 7 50
	useradd -m -g wheel -s /bin/zsh "$name" >/dev/null 2>&1 ||
		usermod -a -G wheel "$name" && mkdir -p /home/"$name" && chown "$name":wheel /home/"$name"
	export repodir="/home/$name/.local/src"
	mkdir -p "$repodir"
	chown -R "$name":wheel "$(dirname "$repodir")"
	echo "$name:$pass1" | chpasswd
	unset pass1 pass2
}

refreshkeys() {
	case "$(readlink -f /sbin/init)" in
	*systemd*)
		whiptail --infobox "Refreshing Arch Keyring..." 7 40
		pacman --noconfirm -S archlinux-keyring >/dev/null 2>&1
		;;
	*)
		whiptail --infobox "Enabling Arch Repositories for a more extensive software collection..." 7 40
		pacman --noconfirm --needed -S \
			artix-keyring artix-archlinux-support >/dev/null 2>&1
		grep -q "^\[extra\]" /etc/pacman.conf ||
			echo "[extra]
Include = /etc/pacman.d/mirrorlist-arch" >>/etc/pacman.conf
		pacman -Sy --noconfirm >/dev/null 2>&1
		pacman-key --populate archlinux >/dev/null 2>&1
		;;
	esac
}

manualinstall() {
	# Installs $1 manually. Used only for AUR helper here.
	# Should be run after repodir is created and var is set.
	pacman -Qq "$1" >/dev/null 2>&1 && return 0
	whiptail --infobox "Installing \"$1\" manually." 7 50
	sudo -u "$name" mkdir -p "$repodir/$1"
	sudo -u "$name" git -C "$repodir" clone --depth 1 --single-branch \
		--no-tags -q "https://aur.archlinux.org/$1.git" "$repodir/$1" ||
		{
			cd "$repodir/$1" || return 1
			sudo -u "$name" git pull --force origin master
		}
	cd "$repodir/$1" || exit 1
	sudo -u "$name" \
		makepkg --noconfirm -si >/dev/null 2>&1 || return 1
}

maininstall() {
	# Installs all needed programs from main repo.
	whiptail --title "CARBS Installation" --infobox "Installing \`$1\` ($n of $total). $1 $2" 9 70
	installpkg "$1"
}

gitmakeinstall() {
	# Optional branch selection: a `G` entry may end in `#branch`
	# (e.g. .../st.git#reflow); without it the default branch is used.
	gitrepourl="${1%%#*}"
	gitbranch="${1#*#}"
	[ "$gitbranch" = "$1" ] && gitbranch=""
	progname="${gitrepourl##*/}"
	progname="${progname%.git}"
	dir="$repodir/$progname"
	whiptail --title "CARBS Installation" \
		--infobox "Installing \`$progname\` ($n of $total) via \`git\` and \`make\`. $(basename "$gitrepourl") $2" 8 70
	sudo -u "$name" git -C "$repodir" clone --depth 1 --single-branch \
		${gitbranch:+--branch=$gitbranch} \
		--no-tags -q "$gitrepourl" "$dir" ||
		{
			cd "$dir" || return 1
			sudo -u "$name" git pull --force origin "${gitbranch:-master}"
		}
	cd "$dir" || exit 1
	make >/dev/null 2>&1
	make install >/dev/null 2>&1
	cd /tmp || return 1
}

aurinstall() {
	whiptail --title "CARBS Installation" \
		--infobox "Installing \`$1\` ($n of $total) from the AUR. $1 $2" 9 70
	echo "$aurinstalled" | grep -q "^$1$" && return 1
	sudo -u "$name" "$aurhelper" -S --noconfirm "$1" >/dev/null 2>&1
}

installationloop() {
	([ -f "$progsfile" ] && sed '/^#/d' "$progsfile" >/tmp/progs.csv) ||
		curl -Ls "$progsfile" | sed '/^#/d' >/tmp/progs.csv
	total=$(wc -l </tmp/progs.csv)
	aurinstalled=$(pacman -Qqm)
	while IFS=, read -r tag program comment; do
		n=$((n + 1))
		echo "$comment" | grep -q "^\".*\"$" &&
			comment="$(echo "$comment" | sed -E "s/(^\"|\"$)//g")"
		case "$tag" in
		"A") aurinstall "$program" "$comment" ;;
		"G") gitmakeinstall "$program" "$comment" ;;
		*) maininstall "$program" "$comment" ;;
		esac
	done </tmp/progs.csv
}

putgitrepo() {
	# Downloads a gitrepo $1 and places the files in $2 only overwriting conflicts
	whiptail --infobox "Downloading and installing config files..." 7 60
	[ -z "$3" ] && branch="master" || branch="$3"
	dir=$(mktemp -d)
	[ ! -d "$2" ] && mkdir -p "$2"
	chown "$name":wheel "$dir" "$2"
	sudo -u "$name" git -C "$repodir" clone --depth 1 \
		--single-branch --no-tags -q --recursive -b "$branch" \
		--recurse-submodules "$1" "$dir" || return 1
	sudo -u "$name" cp -rfT "$dir" "$2"
}

vimplugininstall() {
	# Installs vim plugins.
	whiptail --infobox "Installing neovim plugins..." 7 60
	mkdir -p "/home/$name/.config/nvim/autoload"
	curl -Ls "https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim" >  "/home/$name/.config/nvim/autoload/plug.vim"
	chown -R "$name:wheel" "/home/$name/.config/nvim"
	sudo -u "$name" nvim -c "PlugInstall|q|q"
}

codeextinstall() {
	# Installs VS Code extensions. Idempotent: --install-extension is a
	# no-op for extensions that are already installed.
	whiptail --infobox "Installing VS Code extensions..." 7 60
	for ext in dlasagno.wal-theme vscodevim.vim; do
		sudo -u "$name" -H code-insiders --install-extension "$ext" >/dev/null 2>&1
	done
}

makeuserjs(){
	# Get the Arkenfox user.js and prepare it.
	arkenfox="$pdir/arkenfox.js"
	overrides="$pdir/user-overrides.js"
	userjs="$pdir/user.js"
	ln -fs "/home/$name/.config/firefox/larbs.js" "$overrides"
	[ ! -f "$arkenfox" ] && curl -sL "https://raw.githubusercontent.com/arkenfox/user.js/master/user.js" > "$arkenfox"
	cat "$arkenfox" "$overrides" > "$userjs"
	chown "$name:wheel" "$arkenfox" "$userjs"
}

installffaddons(){
	addonlist="ublock-origin decentraleyes istilldontcareaboutcookies keepassxc-browser darkreader vimium-c tab-volume newtab-adapter privacy-redirect xbs"
	addontmp="$(mktemp -d)"
	# This trap replaces the sudoers-temp one set below, so it must keep
	# cleaning that up too or a crash here leaves passwordless sudo behind.
	trap "rm -fr $addontmp /etc/sudoers.d/larbs-temp" HUP INT QUIT TERM PWR EXIT
	IFS=' '
	sudo -u "$name" mkdir -p "$pdir/extensions/"
	for addon in $addonlist; do
		if [ "$addon" = "ublock-origin" ]; then
			addonurl="$(curl -sL https://api.github.com/repos/gorhill/uBlock/releases/latest | grep -E 'browser_download_url.*\.firefox\.xpi' | cut -d '"' -f 4)"
		else
			addonurl="$(curl --silent "https://addons.mozilla.org/en-US/firefox/addon/${addon}/" | grep -o 'https://addons.mozilla.org/firefox/downloads/file/[^"]*')"
		fi
		file="${addonurl##*/}"
		curl -Lso "$addontmp/$file" "$addonurl"
		id="$(unzip -p "$addontmp/$file" manifest.json | grep "\"id\"")"
		id="${id%\"*}"
		id="${id##*\"}"
		mv "$addontmp/$file" "$pdir/extensions/$id.xpi"
	done
	chown -R "$name:wheel" "$pdir/extensions"
	# Hide the "More from Mozilla" section in about:preferences. Needs
	# toolkit.legacyUserProfileCustomizations.stylesheets, set in the
	# dotfiles' .config/firefox/larbs.js override.
	sudo -u "$name" mkdir -p "$pdir/chrome"
	[ ! -f "$pdir/chrome/userContent.css" ] && printf '%s\n' "#category-more-from-mozilla { display: none !important }" | sudo -u "$name" tee "$pdir/chrome/userContent.css" >/dev/null
}

setup_stow() {
  putgitrepo "$dotfilesrepo" "$repodir/dotfiles" "$repobranch" ||
    error "Failed to clone dotfiles repo."

  rm -rf "/home/$name/.zprofile" "/home/$name/.xprofile" \
         "/home/$name/.local/share/bg" "/home/$name/.config/sxiv" \
         "/home/$name/.gtkrc-2.0"

  chown -R "$name:wheel" "$repodir/dotfiles"

  sudo -u "$name" -H stow \
    --dir="$repodir/dotfiles" \
    --target="/home/$name" \
    --adopt \
    .

  # --adopt moves conflicting host files (e.g. skel's .bashrc) into the
  # repo, overwriting our versions; check them back out to keep ours.
  sudo -u "$name" git -C "$repodir/dotfiles" checkout -- .
}


setup_stow_private() {
  [ -z "$privdotfilesrepo" ] && return 0
  whiptail --infobox "Downloading and installing private config files..." 7 60
  putgitrepo "$privdotfilesrepo" "$repodir/dotfiles-private" "$repobranch" ||
    error "Failed to clone private dotfiles repo."
  chown -R "$name:wheel" "$repodir/dotfiles-private"
  sudo -u "$name" -H stow \
    --dir="$repodir/dotfiles-private" \
    --target="/home/$name" \
    --adopt \
    .

  sudo -u "$name" git -C "$repodir/dotfiles-private" checkout -- .
}


testpkg() {
	case "$1" in
		A)
			result=$(curl -sf "https://aur.archlinux.org/rpc/v5/info?arg[]=$2") || return 1
			echo "$result" | grep -q '"resultcount":0' && return 1
			return 0 ;;
		G)
			gitrepourl="${2%%#*}"
			gitbranch="${2#*#}"
			[ "$gitbranch" = "$2" ] && gitbranch="HEAD"
			# ls-remote exits 0 even for a missing ref, so check for output
			[ -n "$(git ls-remote "$gitrepourl" "$gitbranch" 2>/dev/null)" ] ;;
		*)
			pacman -Si "$2" >/dev/null 2>&1 ;;
	esac
}

testprogs() {
	([ -f "$progsfile" ] && sed '/^#/d' "$progsfile" >/tmp/progs.csv) ||
		curl -Ls "$progsfile" | sed '/^#/d' >/tmp/progs.csv
	total=$(wc -l </tmp/progs.csv)
	missing=0
	while IFS=, read -r tag program comment; do
		progname="${program##*/}"
		progname="${progname%%#*}"
		progname="${progname%.git}"
		if testpkg "$tag" "$program"; then
			printf "[ OK ]  %s\n" "$progname"
		else
			printf "[FAIL]  %s\n" "$progname"
			missing=$((missing + 1))
		fi
	done </tmp/progs.csv
	printf "\n%d of %d packages OK.\n" "$((total - missing))" "$total"
	[ "$missing" -eq 0 ]
}

finalize() {
	whiptail --title "All done!" \
		--msgbox "Congrats! Provided there were no hidden errors, the script completed successfully and all the programs and configuration files should be in place.\\n\\nTo run the new graphical environment, log out and log back in as your new user, then run the command \"startx\" to start the graphical environment (it will start automatically in tty1).\\n\\n.t Corbin" 13 80
}

### THE ACTUAL SCRIPT ###

### This is how everything happens in an intuitive format and order.

[ "${testmode}" = "1" ] && { testprogs; exit $?; }

# Check if user is root on Arch distro. Install whiptail.
pacman --noconfirm --needed -Sy libnewt ||
	error "Are you sure you're running this as the root user, are on an Arch-based distribution and have an internet connection?"

# Welcome user and pick dotfiles.
welcomemsg || error "User exited."

# Get and verify username and password.
getuserandpass || error "User exited."

# Give warning if user already exists.
usercheck || error "User exited."

# Last chance for user to back out before install.
preinstallmsg || error "User exited."

### The rest of the script requires no user input.

# Refresh Arch keyrings.
refreshkeys ||
	error "Error automatically refreshing Arch keyring. Consider doing so manually."

for x in curl ca-certificates base-devel git ntp zsh dash; do
	whiptail --title "CARBS Installation" \
		--infobox "Installing \`$x\` which is required to install and configure other programs." 8 70
	installpkg "$x"
done

whiptail --title "CARBS Installation" \
	--infobox "Synchronizing system time to ensure successful and secure installation of software..." 8 70
ntpd -q -g >/dev/null 2>&1

adduserandpass || error "Error adding username and/or password."

[ -f /etc/sudoers.pacnew ] && cp /etc/sudoers.pacnew /etc/sudoers # Just in case

# Allow user to run sudo without password. Since AUR programs must be installed
# in a fakeroot environment, this is required for all builds with AUR.
trap 'rm -f /etc/sudoers.d/larbs-temp' HUP INT QUIT TERM PWR EXIT
echo "%wheel ALL=(ALL) NOPASSWD: ALL
Defaults:%wheel,root runcwd=*" >/etc/sudoers.d/larbs-temp

# Make pacman colorful, concurrent downloads and Pacman eye-candy.
grep -q "ILoveCandy" /etc/pacman.conf || sed -i "/#VerbosePkgLists/a ILoveCandy" /etc/pacman.conf
sed -Ei "s/^#(ParallelDownloads).*/\1 = 5/;/^#Color$/s/#//" /etc/pacman.conf

# Use all cores for compilation.
sed -i "s/-j2/-j$(nproc)/;/^#MAKEFLAGS/s/^#//" /etc/makepkg.conf

# Don't build or install -debug companion packages from AUR builds.
sed -i "/^OPTIONS=/s/ debug/ !debug/" /etc/makepkg.conf

manualinstall "$aurhelper" || error "Failed to install AUR helper."

# Make sure .*-git AUR packages get updated automatically.
sudo -u "$name" "$aurhelper" -Y --save --devel

# The command that does all the installing. Reads the progs.csv file and
# installs each needed program the way required. Be sure to run this only after
# the user has been created and has priviledges to run sudo without a password
# and all build dependencies are installed.
installationloop

setup_stow

setup_stow_private

# Write urls for newsboat if it doesn't already exist
[ -s "/home/$name/.config/newsboat/urls" ] || {
	mkdir -p "/home/$name/.config/newsboat"
	echo "$rssurls" >"/home/$name/.config/newsboat/urls"
	chown -R "$name:wheel" "/home/$name/.config/newsboat"
}

# Install vim plugins if not alread present.
[ ! -f "/home/$name/.config/nvim/autoload/plug.vim" ] && vimplugininstall

# Install VS Code extensions (only if VS Code made it in via progs.csv).
command -v code-insiders >/dev/null 2>&1 && codeextinstall

# Most important command! Get rid of the beep!
rmmod pcspkr 2>/dev/null
echo "blacklist pcspkr" >/etc/modprobe.d/nobeep.conf

# Make zsh the default shell for the user.
chsh -s /bin/zsh "$name" >/dev/null 2>&1
sudo -u "$name" mkdir -p "/home/$name/.cache/zsh/"
sudo -u "$name" mkdir -p "/home/$name/.config/abook/"
sudo -u "$name" mkdir -p "/home/$name/.config/mpd/playlists/"

# Make dash the default #!/bin/sh symlink.
ln -sfT /bin/dash /bin/sh >/dev/null 2>&1

# dbus UUID must be generated for Artix runit.
dbus-uuidgen >/var/lib/dbus/machine-id

# Use system notifications for Brave on Artix
# Only do it when systemd is not present
[ "$(readlink -f /sbin/init)" != "/usr/lib/systemd/systemd" ] && echo "export \$(dbus-launch)" >/etc/profile.d/dbus.sh

# Enable tap to click
[ ! -f /etc/X11/xorg.conf.d/40-libinput.conf ] && printf 'Section "InputClass"
        Identifier "libinput touchpad catchall"
        MatchIsTouchpad "on"
        MatchDevicePath "/dev/input/event*"
        Driver "libinput"
	# Enable left mouse button by tapping
	Option "Tapping" "on"
EndSection' >/etc/X11/xorg.conf.d/40-libinput.conf

# All this below to get Librewolf installed with add-ons and non-bad settings.

whiptail --infobox "Setting browser privacy settings and add-ons..." 7 60

browserdir="/home/$name/.librewolf"
profilesini="$browserdir/profiles.ini"

# Start librewolf headless so it generates a profile. Then get that profile in a variable.
sudo -u "$name" librewolf --headless >/dev/null 2>&1 &
i=0
until [ -f "$profilesini" ] || [ "$i" -ge 30 ]; do
	sleep 1
	i=$((i + 1))
done
profile="$(sed -n "/Default=.*.default-default/ s/.*=//p" "$profilesini")"
pdir="$browserdir/$profile"

[ -d "$pdir" ] && makeuserjs

[ -d "$pdir" ] && installffaddons

# Kill the now unnecessary librewolf instance.
pkill -u "$name" librewolf

# Allow wheel users to sudo with password and allow several system commands
# (like `shutdown` to run without password).
echo "%wheel ALL=(ALL:ALL) ALL" >/etc/sudoers.d/00-larbs-wheel-can-sudo
echo "%wheel ALL=(ALL:ALL) NOPASSWD: /usr/bin/shutdown,/usr/bin/reboot,/usr/bin/systemctl suspend,/usr/bin/wifi-menu,/usr/bin/mount,/usr/bin/umount,/usr/bin/pacman -Syu,/usr/bin/pacman -Syyu,/usr/bin/pacman -Syyu --noconfirm,/usr/bin/loadkeys,/usr/bin/pacman -Syyuw --noconfirm,/usr/bin/pacman -S -y --config /etc/pacman.conf --,/usr/bin/pacman -S -y -u --config /etc/pacman.conf --" >/etc/sudoers.d/01-larbs-cmds-without-password
echo "Defaults editor=/usr/bin/nvim" >/etc/sudoers.d/02-larbs-visudo-editor
mkdir -p /etc/sysctl.d
echo "kernel.dmesg_restrict = 0" > /etc/sysctl.d/dmesg.conf

# Configure earlyoom: never pick the display stack, prefer node and
# compilers. claude is not preferred: a ballooning one already tops
# oom_score by size, and the bonus only ever killed small sessions.
# -s 40 is sized for zram plus a disk swapfile; the 10% default waits
# through most of a large swap before acting. systemd-oomd must stay off:
# in a startx session the whole desktop is one cgroup, so oomd kills the
# entire session at once.
cat >/etc/default/earlyoom <<'EOF'
# Options to pass to earlyoom (deployed by carbs.sh).
EARLYOOM_ARGS="-r 3600 -m 10 -s 40 --avoid '(^|/)(init|systemd|Xorg|dwm|dwmblocks|st|sshd)$' --prefer '(^|/)(node|cc1plus|cc1|lto1|ld)$'"
EOF
[ "$(readlink -f /sbin/init)" = "/usr/lib/systemd/systemd" ] &&
	systemctl enable earlyoom >/dev/null 2>&1

# Claude Code scratchpads live on the RAM-backed /tmp; clear them after
# 3 idle days instead of the 10-day /tmp default.
mkdir -p /etc/tmpfiles.d
cat >/etc/tmpfiles.d/claude-scratch.conf <<'EOF'
e /tmp/claude-1000 - - - 3d
EOF

# Cleanup
rm -f /etc/sudoers.d/larbs-temp

# Last message! Install complete!
finalize
