// ASTC -> RGBA8 decoder exposed to Godot as the static class AstcNative (GDExtension, raw C interface).
// Decoding is done by ARM astcenc (Apache-2.0); threading is replaced by no-op shims (single thread).
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <cstdio>
#include "astcenc.h"
#include "gdextension_interface.h"

void *operator new(size_t n) { return malloc(n ? n : 1); }
void *operator new[](size_t n) { return malloc(n ? n : 1); }
void operator delete(void *p) noexcept { free(p); }
void operator delete[](void *p) noexcept { free(p); }

extern "C" {

// Returns 0 on success. out must hold w*h*4 bytes.
static int astc_decode_buffer(const uint8_t *file, size_t len, uint8_t *out, uint32_t *ow, uint32_t *oh) {
	if (len < 16 || file[0] != 0x13 || file[1] != 0xAB || file[2] != 0xA1 || file[3] != 0x5C) return 1;
	unsigned bx = file[4], by = file[5], bz = file[6];
	uint32_t w = file[7] | (file[8] << 8) | (file[9] << 16);
	uint32_t h = file[10] | (file[11] << 8) | (file[12] << 16);
	if (bz != 1 || w == 0 || h == 0) return 2;
	*ow = w; *oh = h;
	if (!out) return 0;
	astcenc_config cfg;
	if (astcenc_config_init(ASTCENC_PRF_LDR, bx, by, 1, ASTCENC_PRE_FAST, ASTCENC_FLG_DECOMPRESS_ONLY, &cfg) != ASTCENC_SUCCESS) return 3;
	astcenc_context *ctx = nullptr;
	if (astcenc_context_alloc(&cfg, 1, &ctx) != ASTCENC_SUCCESS) return 4;
	astcenc_image img;
	img.dim_x = w; img.dim_y = h; img.dim_z = 1;
	img.data_type = ASTCENC_TYPE_U8;
	void *slice = out;
	img.data = &slice;
	astcenc_swizzle sw = { ASTCENC_SWZ_R, ASTCENC_SWZ_G, ASTCENC_SWZ_B, ASTCENC_SWZ_A };
	astcenc_error e = astcenc_decompress_image(ctx, file + 16, len - 16, &img, &sw, 0);
	astcenc_context_free(ctx);
	return e == ASTCENC_SUCCESS ? 0 : 5;
}

// --------------------------------------------------------------- GDExtension glue
static GDExtensionInterfaceGetProcAddress get_proc;
static GDExtensionClassLibraryPtr library;
static GDExtensionInterfaceStringNameNewWithLatin1Chars sn_new;
static GDExtensionInterfaceStringToUtf8Chars str_to_utf8;
static GDExtensionInterfaceVariantGetPtrConstructor get_ctor;
static GDExtensionInterfaceVariantGetPtrDestructor get_dtor;
static GDExtensionInterfaceVariantGetPtrBuiltinMethod get_bmethod;
static GDExtensionInterfaceGetVariantToTypeConstructor get_to_type;
static GDExtensionInterfaceGetVariantFromTypeConstructor get_from_type;
static GDExtensionInterfacePackedByteArrayOperatorIndex pba_index;

static GDExtensionPtrBuiltInMethod resize_fn;

// Decodes the .astc file named by the String at `str` into the (already constructed) PackedByteArray `pba`.
static void do_decode(const void *str, void *pba) {
	if (!resize_fn) {
		uint64_t name[1] = {0};
		sn_new(name, "resize", 0);
		resize_fn = get_bmethod(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, name, 848867239);
	}
	GDExtensionInt n = str_to_utf8(str, nullptr, 0);
	char *path = (char *)malloc((size_t)n + 1);
	str_to_utf8(str, path, n);
	path[n] = 0;
	FILE *f = fopen(path, "rb");
	if (!f) { fprintf(stderr, "[astc] cannot open %s\n", path); free(path); return; }
	fseek(f, 0, SEEK_END);
	long len = ftell(f);
	fseek(f, 0, SEEK_SET);
	uint8_t *buf = (uint8_t *)malloc((size_t)len);
	if (buf && fread(buf, 1, (size_t)len, f) == (size_t)len) {
		uint32_t w = 0, h = 0;
		if (astc_decode_buffer(buf, (size_t)len, nullptr, &w, &h) == 0) {
			int64_t sz = (int64_t)w * h * 4;
			const void *a[1] = { &sz };
			int64_t r = 0;
			resize_fn(pba, a, &r, 1);
			uint8_t *dst = pba_index(pba, 0);
			if (dst) {
				int rc = astc_decode_buffer(buf, (size_t)len, dst, &w, &h);
				if (rc != 0) {
					fprintf(stderr, "[astc] decode failed rc=%d %s\n", rc, path);
					int64_t z = 0; const void *a0[1] = { &z }; resize_fn(pba, a0, &r, 1);
				}
			}
		}
	}
	free(buf);
	fclose(f);
	free(path);
}

static void call_decode(void *, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *args, GDExtensionInt argc, GDExtensionVariantPtr ret, GDExtensionCallError *err) {
	uint64_t pba[2] = {0, 0};
	get_ctor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, 0)(pba, nullptr);
	err->error = GDEXTENSION_CALL_OK;
	if (argc < 1) {
		err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;
		err->expected = 1;
	} else {
		uint64_t str[2] = {0, 0};
		get_to_type(GDEXTENSION_VARIANT_TYPE_STRING)(str, (GDExtensionVariantPtr)args[0]);
		do_decode(str, pba);
		get_dtor(GDEXTENSION_VARIANT_TYPE_STRING)(str);
	}
	get_from_type(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY)(ret, pba);
	get_dtor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY)(pba);
}

static void ptrcall_decode(void *, GDExtensionClassInstancePtr, const GDExtensionConstTypePtr *args, GDExtensionTypePtr r_ret) {
	do_decode(args[0], r_ret);
}

static GDExtensionClassInstancePtr create_instance(void *) { return nullptr; }
static void free_instance(void *, GDExtensionClassInstancePtr) {}

static void init_level(void *, GDExtensionInitializationLevel level) {
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	auto reg_class = (GDExtensionInterfaceClassdbRegisterExtensionClass2)get_proc("classdb_register_extension_class2");
	auto reg_method = (GDExtensionInterfaceClassdbRegisterExtensionClassMethod)get_proc("classdb_register_extension_class_method");
	uint64_t cname[1], pname[1], mname[1], aname[1], empty[1], cls_empty[1];
	sn_new(cname, "AstcNative", 0);
	sn_new(pname, "Object", 0);
	GDExtensionClassCreationInfo2 ci;
	memset(&ci, 0, sizeof(ci));
	ci.is_exposed = 1;
	ci.is_abstract = 1;
	ci.create_instance_func = (GDExtensionClassCreateInstance)create_instance;
	ci.free_instance_func = (GDExtensionClassFreeInstance)free_instance;
	reg_class(library, cname, pname, &ci);

	sn_new(mname, "decode_file", 0);
	sn_new(aname, "path", 0);
	empty[0] = 0; cls_empty[0] = 0;
	uint64_t hint_str[2] = {0, 0};
	// hint_string needs a valid String; build an empty one
	GDExtensionPropertyInfo ret_info;
	memset(&ret_info, 0, sizeof(ret_info));
	ret_info.type = GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
	ret_info.name = empty; ret_info.class_name = cls_empty; ret_info.hint_string = hint_str;
	ret_info.usage = 6;
	GDExtensionPropertyInfo arg_info;
	memset(&arg_info, 0, sizeof(arg_info));
	arg_info.type = GDEXTENSION_VARIANT_TYPE_STRING;
	arg_info.name = aname; arg_info.class_name = cls_empty; arg_info.hint_string = hint_str;
	arg_info.usage = 6;
	GDExtensionClassMethodArgumentMetadata arg_meta = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
	GDExtensionClassMethodInfo mi;
	memset(&mi, 0, sizeof(mi));
	mi.name = mname;
	mi.call_func = call_decode;
	mi.ptrcall_func = ptrcall_decode;
	mi.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT | GDEXTENSION_METHOD_FLAG_STATIC;
	mi.has_return_value = 1;
	mi.return_value_info = &ret_info;
	mi.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
	mi.argument_count = 1;
	mi.arguments_info = &arg_info;
	mi.arguments_metadata = &arg_meta;
	reg_method(library, cname, &mi);
}
static void deinit_level(void *, GDExtensionInitializationLevel) {}

__attribute__((visibility("default")))
GDExtensionBool astc_native_init(GDExtensionInterfaceGetProcAddress p_get_proc_address, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_init) {
	get_proc = p_get_proc_address;
	library = p_library;
	sn_new = (GDExtensionInterfaceStringNameNewWithLatin1Chars)get_proc("string_name_new_with_latin1_chars");
	str_to_utf8 = (GDExtensionInterfaceStringToUtf8Chars)get_proc("string_to_utf8_chars");
	get_ctor = (GDExtensionInterfaceVariantGetPtrConstructor)get_proc("variant_get_ptr_constructor");
	get_dtor = (GDExtensionInterfaceVariantGetPtrDestructor)get_proc("variant_get_ptr_destructor");
	get_bmethod = (GDExtensionInterfaceVariantGetPtrBuiltinMethod)get_proc("variant_get_ptr_builtin_method");
	get_to_type = (GDExtensionInterfaceGetVariantToTypeConstructor)get_proc("get_variant_to_type_constructor");
	get_from_type = (GDExtensionInterfaceGetVariantFromTypeConstructor)get_proc("get_variant_from_type_constructor");
	pba_index = (GDExtensionInterfacePackedByteArrayOperatorIndex)get_proc("packed_byte_array_operator_index");
	r_init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	r_init->userdata = nullptr;
	r_init->initialize = init_level;
	r_init->deinitialize = deinit_level;
	return 1;
}

}
