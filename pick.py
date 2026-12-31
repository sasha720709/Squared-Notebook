import json, subprocess
# The newest iPad Pro 13 of the oldest and the newest system there is.
all = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'devices', 'available', '-j']))['devices']
found = []
for system, devices in all.items():
    if '.iOS-' not in system: continue
    number = tuple(int(x) for x in system.split('.iOS-')[1].split('-'))
    pads = [d for d in devices if 'iPad Pro 13' in d['name']] or [d for d in devices if 'iPad' in d['name']]
    if pads: found.append((number, pads[-1]['udid'], pads[-1]['name']))
found.sort()
for number, id, name in ([found[-1]] if len(found) == 1 else [found[0], found[-1]]): print(id, '.'.join(map(str, number)), name.replace(' ', '_'))
