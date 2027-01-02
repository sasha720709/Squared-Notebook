# Compiles what is in the working copy on the branch "notebook-compiles", beside the TestFlight builds.
W=${1:-/home/claude/squared-notebook}
cd /tmp/chk && rm -rf SquaredNotebook SquaredNotebook.xcodeproj SquaredNotebook.xcworkspace Podfile Podfile.lock Info.plist SquaredNotebook.entitlements .github/words.py
rm -rf Handover ShareMenu ShareMenu-Info.plist ShareMenu.entitlements; for f in Handover ShareMenu ShareMenu-Info.plist ShareMenu.entitlements; do [ -e $W/$f ] && cp -r $W/$f .; done
rm -rf ci_scripts; cp -r $W/{ci_scripts,SquaredNotebook,SquaredNotebook.xcodeproj,Podfile,Info.plist,SquaredNotebook.entitlements,.gitignore} .
for f in SquaredNotebook.xcworkspace Podfile.lock; do [ -e $W/$f ] && cp -r $W/$f .; done
[ -f $W/.github/words.py ] && cp $W/.github/words.py .github/
git add -A && git commit -qm "Only compiles

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_014eoQdE9nD4xBRUe3TVd8Kv"; git push -qf origin HEAD:refs/heads/notebook-compiles 2>&1 | grep -v "remote\|negotiation\|acknowledg"
