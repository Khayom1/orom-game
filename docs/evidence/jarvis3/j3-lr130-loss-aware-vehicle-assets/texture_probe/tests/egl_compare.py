"""Optional real EGL/GLES upload + texelFetch/readback, explicitly software-rendered."""
from __future__ import annotations

import ctypes as C
import os

from fixtures import SIZE, atlas

P, I, U, Ch = C.c_void_p, C.c_int, C.c_uint, C.c_char_p
EGL_NONE = 0x3038
GL_TEXTURE_2D = 0x0DE1
GL_RGB8_ETC2, GL_RGBA8_ETC2_EAC, GL_RGBA_ASTC_4x4 = 0x9274, 0x9278, 0x93B0
GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE = 0x8058, 0x1908, 0x1401
COMPRESSED = {"opaque_etc2": GL_RGB8_ETC2, "alpha_etc2": GL_RGBA8_ETC2_EAC,
              "opaque_astc": GL_RGBA_ASTC_4x4, "alpha_astc": GL_RGBA_ASTC_4x4}


class EGLUnavailable(RuntimeError):
    pass


def _fn(lib, name, result, *argtypes):
    f = getattr(lib, name)
    f.argtypes = argtypes
    f.restype = result
    return f


class Surface:
    def __init__(self):
        self.egl = C.CDLL("libEGL.so.1")
        self.gl = C.CDLL("libGLESv2.so.2")
        self.config = P()
        self.display = self.context = self.surface = None

    def e(self, name, result, *args):
        return _fn(self.egl, "egl" + name, result, *args)

    def g(self, name, result, *args):
        return _fn(self.gl, "gl" + name, result, *args)

    def require(self, ok, state):
        if not ok:
            raise EGLUnavailable(f"{state} (EGL 0x{self.e('GetError', U)():04x})")

    def start(self):
        self.display = self.e("GetPlatformDisplay", P, U, P, P)(0x31DD, None, None)  # EGL_PLATFORM_SURFACELESS_MESA
        self.require(self.display, "no surfaceless EGL display")
        major, minor = I(), I()
        self.require(self.e("Initialize", U, P, P, P)(self.display, C.byref(major), C.byref(minor)),
                     "no initialized surfaceless EGL")
        attrs = (I * 13)(0x3033, 1, 0x3040, 0x40, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3021, 8, EGL_NONE)
        n = I()
        self.require(self.e("ChooseConfig", U, P, P, P, I, P)(self.display, attrs, C.byref(self.config), 1,
                                                              C.byref(n)) and n.value == 1, "no RGBA8888 GLES3 config")
        self.require(self.e("BindAPI", U, U)(0x30A0), "cannot bind GLES API")
        self.context = self.e("CreateContext", P, P, P, P, P)(self.display, self.config, None,
                                                              (I * 3)(0x3098, 3, EGL_NONE))
        self.require(self.context, "cannot create GLES3 context")
        self.surface = self.e("CreatePbufferSurface", P, P, P, P)(self.display, self.config,
                                                                  (I * 5)(0x3057, SIZE, 0x3056, SIZE, EGL_NONE))
        self.require(self.surface, "cannot create RGBA8888 pbuffer")
        self.require(self.e("MakeCurrent", U, P, P, P, P)(self.display, self.surface, self.surface, self.context),
                     "cannot make EGL context current")
        get_string = self.g("GetString", Ch, U)
        get_ext = self.g("GetStringi", Ch, U, U)
        ext_count = I()
        self.g("GetIntegerv", None, U, P)(0x821D, C.byref(ext_count))
        self.exts = {get_ext(0x1F03, i).decode() for i in range(ext_count.value)}
        return {"egl_version": f"{major.value}.{minor.value}", "gl_version": get_string(0x1F02).decode(),
                "gl_renderer": get_string(0x1F01).decode(), "gl_vendor": get_string(0x1F00).decode(),
                "astc_ldr_extension_reported": "GL_KHR_texture_compression_astc_ldr" in self.exts,
                "etc2_core_gles3": True, "platform": "EGL_PLATFORM_SURFACELESS_MESA"}

    def close(self):
        if self.display:
            self.e("MakeCurrent", U, P, P, P, P)(self.display, None, None, None)
            if self.surface:
                self.e("DestroySurface", U, P, P)(self.display, self.surface)
            if self.context:
                self.e("DestroyContext", U, P, P)(self.display, self.context)
            self.e("Terminate", U, P)(self.display)

    def shader(self, typ, src):
        shader = self.g("CreateShader", U, U)(typ)
        self.g("ShaderSource", None, U, I, P, P)(shader, 1, (Ch * 1)(src), None)
        self.g("CompileShader", None, U)(shader)
        status = I()
        self.g("GetShaderiv", None, U, U, P)(shader, 0x8B81, C.byref(status))
        if not status.value:
            msg = C.create_string_buffer(1024)
            self.g("GetShaderInfoLog", None, U, I, P, P)(shader, len(msg), None, msg)
            raise EGLUnavailable("shader compile " + msg.value.decode(errors="replace"))
        return shader

    def program(self):
        v = b"""#version 300 es
        void main() {
            vec2 p[3] = vec2[3](vec2(-1.0,-1.0),vec2(3.0,-1.0),vec2(-1.0,3.0));
            gl_Position = vec4(p[gl_VertexID], 0.0, 1.0);
        }"""
        f = b"""#version 300 es
        precision highp float;
        uniform highp sampler2D source_atlas;
        out vec4 result;
        void main() {
            result = texelFetch(source_atlas, ivec2(gl_FragCoord.xy), 0);
        }"""
        prog = self.g("CreateProgram", U)()
        for typ, shader in ((0x8B31, v), (0x8B30, f)):
            s = self.shader(typ, shader)
            self.g("AttachShader", None, U, U)(prog, s)
            self.g("DeleteShader", None, U)(s)
        self.g("LinkProgram", None, U)(prog)
        status = I()
        self.g("GetProgramiv", None, U, U, P)(prog, 0x8B82, C.byref(status))
        if not status.value:
            raise EGLUnavailable("shader linking failed")
        self.g("UseProgram", None, U)(prog)
        loc = self.g("GetUniformLocation", I, U, Ch)(prog, b"source_atlas")
        if loc < 0:
            raise EGLUnavailable("sampler uniform missing")
        self.g("Uniform1i", None, I, I)(loc, 0)
        self.g("Viewport", None, I, I, I, I)(0, 0, SIZE, SIZE)
        self.g("Disable", None, U)(0x0BD0)  # dithering
        self.g("Disable", None, U)(0x0BE2)  # blending
        self.g("PixelStorei", None, U, I)(0x0D05, 1)
        self.g("PixelStorei", None, U, I)(0x0CF5, 1)
        return prog

    def sample(self, payload, gl_format, compressed):
        tid = U()
        error = self.g("GetError", U)
        self.g("GenTextures", None, I, P)(1, C.byref(tid))
        self.g("BindTexture", None, U, U)(GL_TEXTURE_2D, tid.value)
        try:
            set_param = self.g("TexParameteri", None, U, U, I)
            for k in (0x2800, 0x2801):
                set_param(GL_TEXTURE_2D, k, 0x2600)  # nearest
            for k in (0x2802, 0x2803):
                set_param(GL_TEXTURE_2D, k, 0x812F)  # clamp to edge
            buf = C.create_string_buffer(payload)
            prior = error()
            if prior:
                return {"status": "SETUP_REJECT", "gl_error": f"0x{prior:04x}"}, None
            if compressed:
                self.g("CompressedTexImage2D", None, U, I, U, I, I, I, I, P)(
                    GL_TEXTURE_2D, 0, gl_format, SIZE, SIZE, 0, len(payload), buf)
            else:
                self.g("TexImage2D", None, U, I, I, I, I, I, U, U, P)(
                    GL_TEXTURE_2D, 0, gl_format, SIZE, SIZE, 0, GL_RGBA, GL_UNSIGNED_BYTE, buf)
            status = error()
            if status:
                return {"status": "UPLOAD_REJECT", "gl_error": f"0x{status:04x}"}, None
            self.g("DrawArrays", None, U, I, I)(0x0004, 0, 3)
            result = (C.c_ubyte * (SIZE * SIZE * 4))()
            self.g("ReadPixels", None, I, I, I, I, U, U, P)(0, 0, SIZE, SIZE, GL_RGBA, GL_UNSIGNED_BYTE, result)
            status = error()
            if status:
                return {"status": "DRAW_READBACK_REJECT", "gl_error": f"0x{status:04x}"}, None
            return {"status": "GLES_READBACK_OK", "gl_error": "0x0000"}, bytes(result)
        finally:
            self.g("DeleteTextures", None, I, P)(1, C.byref(tid))


def exercise(compressed: dict[str, list[bytes]], decoded: dict[str, bytes]) -> dict:
    from run import color_metrics, sha

    # No GPU/device attempt here. Optional witness forces then verifies a software driver.
    override = {"LIBGL_ALWAYS_SOFTWARE": "1", "MESA_SHADER_CACHE_DISABLE": "true"}
    old_env = {key: os.environ.get(key) for key in override}
    os.environ.update(override)
    surface = None
    identity = None
    output = {"schema": "orom.lr130.texture.surfaceless/1",
              "scope": "GLES3 driver upload/sample/readback, separate from headless Godot importer; no A35/hardware evidence",
              "actual_physical_gpu_measured": False, "gpu_residency_measured": False}
    try:
        surface = Surface()
        identity = surface.start()
        if not any(s in identity["gl_renderer"].lower() for s in ("llvmpipe", "softpipe", "swrast")):
            raise EGLUnavailable("actual renderer is not a recognized software implementation; skipped")
        prog = surface.program()
        try:
            rows = {}
            for key, fmt in (("rgba8_reference", GL_RGBA8), *COMPRESSED.items()):
                is_compressed = key != "rgba8_reference"
                raw = compressed[key][0] if is_compressed else atlas("alpha")
                row, out = surface.sample(raw, fmt, is_compressed)
                row["gl_internal_format"] = f"0x{fmt:04x}"
                row["uploaded_attempt_bytes"] = len(raw)
                row["uploaded_attempt_sha256"] = sha(raw)
                if out is not None:
                    want = decoded[key][:len(out)] if is_compressed else raw
                    row["rgba8_readback_sha256"] = sha(out)
                    row["rgba8_readback_bytes"] = len(out)
                    row["driver_vs_godot_cpu"] = color_metrics(want, out)
                rows[key] = row
            if rows["rgba8_reference"].get("rgba8_readback_sha256") != sha(atlas("alpha")):
                raise EGLUnavailable("RGBA8 control failed byte parity; comparisons invalid")
            invalid = compressed["opaque_etc2"][0][:-1]
            reject, unexpected = surface.sample(invalid, GL_RGB8_ETC2, True)
            if reject != {"status": "UPLOAD_REJECT", "gl_error": "0x0501"} or unexpected is not None:
                raise EGLUnavailable("truncated ETC2 upload did not fail GL_INVALID_VALUE")
            rows["reject_truncated_etc2"] = reject | {"uploaded_attempt_bytes": len(invalid),
                                                   "uploaded_attempt_sha256": sha(invalid)}
        finally:
            surface.g("DeleteProgram", None, U)(prog)
    except (AttributeError, OSError, EGLUnavailable) as e:
        return output | {"graphics_identity": identity, "status": "HOLD", "reason": str(e), "rows": {}}
    finally:
        if surface is not None:
            surface.close()
        for key, value in old_env.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
    return output | {"graphics_identity": identity, "status": "SOFTWARE_GRAPHICS_CONTROL_PASS", "rows": rows}
