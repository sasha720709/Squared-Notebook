import base64, os, subprocess, sys
# The upper 48 points of a picture of the screen, small enough for the log.
path, name = sys.argv[1:3]
size = subprocess.check_output(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', path]).decode().split()
wide, high = int(size[size.index('pixelWidth:') + 1]), int(size[size.index('pixelHeight:') + 1])
subprocess.check_call(['sips', '--cropToHeightWidth', '96', str(wide), '--cropOffset', '0', '0', path, '--out', '/tmp/top.png'], stdout=subprocess.DEVNULL)
subprocess.check_call(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '80', '/tmp/top.png', '--out', '/tmp/top.jpg'], stdout=subprocess.DEVNULL)
print('Z T size', wide, high, os.path.getsize('/tmp/top.jpg'))
text = base64.b64encode(open('/tmp/top.jpg', 'rb').read()).decode()
print('P: begin ' + name)
for i in range(0, len(text), 3000): print('P:' + text[i:i + 3000])
print('P: end')
