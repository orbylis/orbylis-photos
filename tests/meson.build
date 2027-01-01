test_schema_dir = meson.current_build_dir() / 'schemas'

test_schemas = custom_target(
    'test-schemas',
    input: [
        meson.project_source_root() / 'data' / meson.project_name() + '.gschema.xml',
        meson.project_source_root() / 'data' / 'io.elementary.photos.gschema.xml'
    ],
    output: 'gschemas.compiled',
    command: [
        'sh', '-c', 'mkdir -p "$0" && cp "$@" "$0" && glib-compile-schemas --strict --targetdir="$0" "$0"',
        test_schema_dir, '@INPUT@'
    ],
    build_by_default: true
)

test_env = environment()
test_env.set('GSETTINGS_SCHEMA_DIR', test_schema_dir)
test_env.set('GSETTINGS_BACKEND', 'memory')
test_env.set('TEST_DATA_DIR', meson.current_source_dir() / 'data')

foreach suite : ['formats', 'google', 'import', 'library', 'settings-migration', 'ui']
    test(suite, photos_tests,
        args: ['-p', '/' + suite],
        env: test_env,
        depends: test_schemas,
        protocol: 'tap',
        timeout: 300,
        # Each one brings up the whole app on the display
        is_parallel: false
    )
endforeach
