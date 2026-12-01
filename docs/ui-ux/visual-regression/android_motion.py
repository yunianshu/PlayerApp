"""Record the four Android tabs and a theme change on the 390 dp QA emulator."""

import argparse
import json
from pathlib import Path
import re
import subprocess
import time
import uuid
import xml.etree.ElementTree as ET

import cv2


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('serial')
    parser.add_argument('output', type=Path)
    parser.add_argument('--adb', default='adb')
    args = parser.parse_args()
    adb = [args.adb, '-s', args.serial]

    def call(*arguments):
        return subprocess.check_output([*adb, *map(str, arguments)], timeout=120).decode('utf-8', errors='replace')

    def tap(x, y):
        call('shell', 'input', 'tap', x, y)
        time.sleep(.8)

    if call('shell', 'getprop', 'ro.kernel.qemu').strip() != '1' or '780x1688' not in call('shell', 'wm', 'size'):
        parser.error('Use the dedicated 780x1688 Android test emulator.')
    args.output.mkdir(parents=True, exist_ok=True)
    name = 'runtrail-motion-' + uuid.uuid4().hex
    tree = f'/sdcard/{name}.xml'
    remote = f'/sdcard/{name}.mp4'
    movie = args.output/'android-navigation.mp4'
    call('shell', 'am', 'start', '-W', '-n', 'com.runtrail.runtrail/.MainActivity')
    try:
        # Locate the selectable theme from its accessible name before recording.
        tap(688, 1530)
        tap(700, 125)
        call('shell', 'uiautomator', 'dump', tree)
        menu = ET.fromstring(call('shell', 'cat', tree))
        dark = next(node for node in menu.iter('node')
                    if {'Night run', '高燃运动'}.intersection(node.get('content-desc', '').splitlines()))
        left, top, right, bottom = map(int, re.findall(r'\d+', dark.get('bounds')))
        call('shell', 'input', 'keyevent', '4')
        time.sleep(.7)
        tap(92, 1530)
        with subprocess.Popen([*adb, 'shell', 'screenrecord', '--size', '624x1350',
                               '--bit-rate', '1800000', '--time-limit', '10', remote]) as recorder:
            time.sleep(.8)
            for x in (245, 536, 688):
                tap(x, 1530)
            tap(700, 125)
            tap((left + right)//2, (top + bottom)//2)
            tap(92, 1530)
            if recorder.wait(timeout=20):
                raise RuntimeError('Android screenrecord failed.')
        call('pull', remote, movie)
    finally:
        call('shell', 'rm', '-f', tree, remote)

    video = cv2.VideoCapture(str(movie))
    count = 0
    uniform = []
    roi = [12, 75, 612, 1230]
    try:
        rate = video.get(cv2.CAP_PROP_FPS)
        while True:
            ok, frame = video.read()
            if not ok:
                break
            left, top, right, bottom = roi
            if frame[top:bottom, left:right].std() < 8:
                uniform.append(count)
            count += 1
    finally:
        video.release()
    if count == 0 or rate <= 0:
        raise RuntimeError('No recorded Android frames could be decoded.')
    evidence = {'frames': count, 'videoFps': rate, 'clipSeconds': count/rate,
                'videoSize': [624, 1350], 'applicationRoi': roi,
                'standardDeviationThreshold': 8, 'lowContrastFrames': uniform}
    (args.output/'android-motion.json').write_text(json.dumps(evidence, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(evidence))
    if uniform:
        raise RuntimeError('Inspect the near-uniform application frames in the capture.')


if __name__ == '__main__':
    main()
