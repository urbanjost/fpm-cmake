
fpm-cmake — generate a standalone |CMakeLists.txt| from an |fpm| project 

[**fpm-cmake**](https://github.com/urbanjost/fpm-cmake) is an ingrained
fpm plugin that reads an |fpm.toml| manifest, resolves transitive package
dependencies via |fpm|’s model builder, and generates a standalone
|CMakeLists.txt| file.

### Why |fpm-cmake|?

While |fpm| makes day-to-day Fortran development effortless, downstream
users, Linux packagers, or mixed-language workflows often require a
CMake build. |fpm-cmake| bridges that gap by translating your existing |
fpm| project into native CMake and CTest targets: 

  * *Transitive dependency resolution:* Wires |fpm| dependencies (such
    as |stdlib| and |test-drive|) into isolated static library targets
    (|<pkg>_lib|) with dedicated |Fortran_MODULE_DIRECTORY| paths.
  * *Dev-dependency isolation:* Links |[dev-dependencies]| strictly to |
    [[test]]| targets without polluting library targets.
  * *Mixed-language & preprocessing support:* Handles Fortran, C, and C+
    + sources (|include-dir| paths, |LINKER_LANGUAGE Fortran|), |fypp|
    preprocessing rules, OpenMP flags, and |debug| / |release| profiles.
  * *CTest & install rules:* Registers |[[test]]| executables with |
    add_test()| and emits |GNUInstallDirs| |install()| targets for
    libraries, |.mod| files, and applications. 

Full CLI build options on the command line are passed to fpm(1), a
man-page document in both *roff and HTML is provided, and test cases
are included (currently requires bash(1) ).

Since I primarily do not work with CMake, feedback, bug reports, and
edge-case tests from CMake users in the community are valued and welcome!

2026-12-11
