#!/usr/bin/env python3
"""Reject empty or uniform captures, not an artistic-quality certificate."""
import sys
from PIL import Image, ImageStat
im = Image.open(sys.argv[1]).convert('RGB')
assert im.width >= 640 and im.height >= 360, f'Unexpected capture size {im.size}'
stddev = ImageStat.Stat(im).stddev
assert max(stddev) > 12, f'Uniform or empty capture: {stddev}'
print('Nonuniform scene capture:', im.size, 'RGB standard deviations:', stddev)
