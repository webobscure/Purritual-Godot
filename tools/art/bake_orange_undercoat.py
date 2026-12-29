#!/usr/bin/env python3
"""Bake the live Orange cat's ventral pigment. Build-time only: numpy / scipy / Pillow.

Usage: python tools/art/bake_orange_undercoat.py . assets/models/cats/c2_cat/export/orange_tabby_grounded.png
The two original stripe channels and the original source PNG used by endings stay intact.
"""
import argparse
import json
from pathlib import Path
import struct

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt


def smooth_under(y):
    t = np.clip((0.1 - y) / 0.7, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def body_uvs_normals_faces(model):
    raw = model.read_bytes()
    length = struct.unpack_from('<I', raw, 12)[0]
    gltf = json.loads(raw[20:20 + length])
    data = raw[28 + length:]
    body = gltf['meshes'][0]['primitives'][0]

    def read(index):
        accessor = gltf['accessors'][index]
        view = gltf['bufferViews'][accessor['bufferView']]
        dtype = np.dtype({5123: '<u2', 5125: '<u4', 5126: '<f4'}[accessor['componentType']])
        dim = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[accessor['type']]
        assert 'sparse' not in accessor, 'Unexpected source layout'
        return np.ndarray((accessor['count'], dim), dtype, data,
                          offset=view.get('byteOffset', 0) + accessor.get('byteOffset', 0),
                          strides=(view.get('byteStride', dtype.itemsize * dim), dtype.itemsize)).copy()

    uv = read(body['attributes']['TEXCOORD_0'])
    normals = read(body['attributes']['NORMAL']) + read(body['targets'][-1]['NORMAL'])
    normals /= np.maximum(np.linalg.norm(normals, axis=1)[:, None], 1e-10)
    return uv, normals, read(body['indices']).reshape(-1, 3)


def bake(root, output):
    assets = root / 'assets/models/cats/c2_cat/export'
    uv, normals, triangles = body_uvs_normals_faces(assets / 'c2_cat.glb')
    source = np.array(Image.open(assets / 'orange_tabby_mask.png').convert('RGB'))
    assert not source[:, :, 2].any(), 'Base texture gained another data channel'
    h, w = source.shape[:2]
    accum = np.zeros((h, w))
    count = np.zeros((h, w))
    # glTF uses top-left UV. Texel centres match the runtime sampler.
    for tri in triangles:
        pts = uv[tri] * [w, h] - 0.5
        lo = np.maximum(np.ceil(pts.min(axis=0)).astype(int), 0)
        hi = np.minimum(np.floor(pts.max(axis=0)).astype(int), [w - 1, h - 1])
        if np.any(hi < lo):
            continue
        a, b, c = pts
        v, u = b - a, c - a
        det = v[0] * u[1] - v[1] * u[0]
        if abs(det) < 1e-10:
            continue
        y, x = np.mgrid[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1]
        dx, dy = x - a[0], y - a[1]
        wb = (dx * u[1] - dy * u[0]) / det
        wc = (v[0] * dy - v[1] * dx) / det
        wa = 1.0 - wb - wc
        active = (wa >= -1e-7) & (wb >= -1e-7) & (wc >= -1e-7)
        iy, ix = y[active], x[active]
        ny = wa * normals[tri[0], 1] + wb * normals[tri[1], 1] + wc * normals[tri[2], 1]
        accum[iy, ix] += smooth_under(ny[active])
        count[iy, ix] += 1
    # Average overlapping UV samples and pad chart edges so lower mips don't see black seams.
    mask = accum / np.maximum(count, 1)
    nearest = distance_transform_edt(count == 0, return_distances=False, return_indices=True)
    mask = mask[tuple(nearest)]
    target = source.copy()
    target[:, :, 2] = np.round(np.clip(mask, 0, 1) * 255).astype('u1')
    assert np.array_equal(target[:, :, :2], source[:, :, :2])
    Image.fromarray(target).save(output, optimize=True)
    print(f'{len(triangles)} source triangles; {np.count_nonzero(count)} chart texels; RG stripes exact.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    bake(args.project, args.output)
