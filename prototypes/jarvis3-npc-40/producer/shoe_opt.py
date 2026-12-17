"""Endpoint QEM for hm08 shoes. Preserve original positions, UV seams, skin and extrema."""
import numpy as np


def _edges(faces):
    return np.unique(np.sort(np.stack((faces, np.roll(faces, 1, axis=1)), axis=2).reshape(-1, 2),
                             axis=1), axis=0, return_counts=True)


def _uv_area(x):
    u, v = x[:, 1] - x[:, 0], x[:, 2] - x[:, 0]
    return u[:, 0]*v[:, 1] - u[:, 1]*v[:, 0]


def _cross(x):
    return np.cross(x[:, 1]-x[:, 0], x[:, 2]-x[:, 0])


def simplify(shoe, target=1700):
    """Return (xyz, uv, triangles[face,corner,(v,vt)], weights). No new or moved vertices."""
    x, uv, source, weights = shoe
    if len(source) <= target:
        return list(shoe)
    if target < 1 or not np.isfinite(x).all() or not np.isfinite(uv).all():
        raise ValueError("invalid shoe data")
    f, t = source[:, :, 0].copy(), source[:, :, 1].copy()
    aliases = np.unique(source.reshape(-1, 2), axis=0)
    lock = np.bincount(aliases[:, 0], minlength=len(x)) != 1
    texcoord = np.zeros(len(x), dtype=int)
    texcoord[aliases[:, 0]] = aliases[:, 1]
    edges, counts = _edges(f)
    if (counts > 2).any():
        raise ValueError("non-manifold source")
    border = edges[counts == 1]
    lock[border.ravel()] = True
    # Do not lose an original support point or a horizontal/depth extremum on either foot.
    for sign in (-1, 1):
        pick = np.flatnonzero(sign*x[:, 0] > 0)
        if pick.size:
            lock[pick[x[pick].argmin(axis=0)]] = True
            lock[pick[x[pick].argmax(axis=0)]] = True
            lock[pick[x[pick, 1] <= x[pick, 1].min()+.0005]] = True

    normals = _cross(x[f])
    areas = np.linalg.norm(normals, axis=1)
    if (areas <= 1e-13).any() or (np.abs(_uv_area(uv[t])) <= 1e-12).any():
        raise ValueError("degenerate source triangle")
    normals /= areas[:, None]
    p = np.column_stack((normals, -np.einsum("ij,ij->i", normals, x[f[:, 0]])))
    Q = np.zeros((len(x), 4, 4))
    planes = p[:, :, None]*p[:, None, :]
    for col in f.T:
        np.add.at(Q, col, planes)

    while len(f) > target:
        edges, counts = _edges(f)
        choices = edges[(counts == 2) & ~lock[edges].any(axis=1)]
        if not len(choices):
            break
        ends = np.vstack((choices, choices[:, ::-1]))
        a, b = ends.T
        dest = np.column_stack((x[b], np.ones(len(b))))
        cost = np.einsum("ij,ijk,ik->i", dest, Q[a], dest)
        cost += .0015*((x[a]-x[b])**2).sum(1)
        cost += .0004*((weights[a]-weights[b])**2).sum(1)
        cost += .0003*((uv[texcoord[a]]-uv[texcoord[b]])**2).sum(1)
        adjacent = [set() for _ in x]
        owner = [[] for _ in x]
        for j, tri in enumerate(f.tolist()):
            for v in tri:
                adjacent[v].update(tri)
                owner[v].append(j)
        old_n, old_area = _cross(x[f]), _uv_area(uv[t])
        redirect = np.arange(len(x))
        touched = np.zeros(len(x), dtype=bool)
        changed = 0
        for drop, keep in ends[np.argsort(cost, kind="stable")].tolist():
            if touched[drop] or touched[keep]:
                continue
            # Interior edge link condition prevents pinches and topology changes.
            if len(adjacent[drop] & adjacent[keep]) != 4:
                continue
            where = np.asarray(owner[drop])
            where = where[~(f[where] == keep).any(axis=1)]
            if not len(where):
                continue
            select = f[where] == drop
            g = np.where(select, keep, f[where])
            u = np.where(select, texcoord[keep], t[where])
            new_n = _cross(x[g])
            area_ratio = np.linalg.norm(new_n, axis=1)/np.linalg.norm(old_n[where], axis=1)
            if (area_ratio < .12).any():
                continue
            cos = np.einsum("ij,ij->i", old_n[where], new_n) / (
                np.linalg.norm(new_n, axis=1)*np.linalg.norm(old_n[where], axis=1))
            stretch = _uv_area(uv[u]) / old_area[where] / area_ratio
            if cos.min() < .77 or stretch.min() < .48 or stretch.max() > 2.0:
                continue
            redirect[drop] = keep
            touched[list(adjacent[drop] | adjacent[keep])] = True
            Q[keep] += Q[drop]
            changed += 1
            if len(f) - 2*changed <= target:
                break
        if not changed:
            break
        new_f = redirect[f]
        t = np.where(new_f == f, t, texcoord[new_f])
        survive = np.all(new_f != np.roll(new_f, 1, axis=1), axis=1)
        f, t = new_f[survive], t[survive]
    edges, counts = _edges(f)
    if (counts > 2).any() or not np.array_equal(border, edges[counts == 1]):
        raise ValueError("simplification changed the open boundary")
    if len(np.unique(np.sort(f, axis=1), axis=0)) != len(f):
        raise ValueError("duplicate triangles")
    return [x, uv, np.stack((f, t), axis=2), weights]
