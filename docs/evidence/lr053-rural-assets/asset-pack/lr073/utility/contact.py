"""Optional NumPy check: detect disconnected decorative detail in the released GLBs."""
from collections import defaultdict


def components(faces, positions):
    # Split on exact geometric vertices; hard edges have separate attribute indices.
    links = defaultdict(list)
    for i, tri in enumerate(faces):
        for j in tri:
            links[positions[j]].append(i)
    seen = set()
    groups = []
    for i in range(len(faces)):
        if i in seen:
            continue
        seen.add(i)
        group = [i]
        for f in group:
            for j in faces[f]:
                for g in links.pop(positions[j], []):
                    if g not in seen:
                        seen.add(g)
                        group.append(g)
        groups.append(group)
    return groups


def contacts(positions, faces):
    """Require every shell to have a path of actual surface intersections to the support."""
    import numpy as np
    groups = components(faces, positions)
    tris = np.asarray(positions)[np.asarray(faces)]
    lo, hi = tris.min(axis=1), tris.max(axis=1)
    minimum = np.stack([lo[g].min(axis=0) for g in groups])
    maximum = np.stack([hi[g].max(axis=0) for g in groups])

    def pierces(a, b):
        # Segment against triangle. Parallel faces alone do not count as support.
        dot = lambda x,y: np.einsum('...i,...i->...', x, y)
        edge1, edge2 = (b[:, k]-b[:, 0] for k in (1, 2))
        for i in range(3):
            direction = a[:, (i+1) % 3]-a[:, i]
            offset = a[:, i]-b[:, 0]
            perp = np.cross(direction, edge2)
            q = np.cross(offset, edge1)
            det = dot(edge1, perp)
            inv = np.divide(1, det, out=np.zeros_like(det), where=np.abs(det) > 1e-16)
            u = dot(offset, perp)*inv
            v = dot(direction, q)*inv
            t = dot(edge2, q)*inv
            if ((inv != 0) & (u >= -1.e-7) & (v >= -1.e-7) & (u+v <= 1.0000001)
                    & (t >= -1.e-7) & (t <= 1.0000001)).any():
                return True
        return False

    seed = minimum[:, 1].argmin()
    connected, stack = {seed}, [seed]
    while stack:
        i = stack.pop()
        candidates = np.flatnonzero(((minimum[i] <= maximum) & (maximum[i] >= minimum)).all(axis=1))
        for j in candidates:
            if j in connected:
                continue
            a, b = np.asarray(groups[i]), np.asarray(groups[j])
            x, y = np.nonzero(((lo[a, None] <= hi[b]) & (hi[a, None] >= lo[b])).all(axis=2))
            if x.size and (pierces(tris[a[x]], tris[b[y]]) or pierces(tris[b[y]], tris[a[x]])):
                connected.add(j)
                stack.append(j)
    missing = sorted(set(range(len(groups))) - connected)
    if missing:
        raise ValueError(f'{len(missing)} unsupported components: '
                         f'{((minimum[missing]+maximum[missing])*.5).round(4).tolist()}')
    return len(groups)
