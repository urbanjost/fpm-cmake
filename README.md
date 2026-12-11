<!--
![fortran fpm cmake](./docs/images/fpm-cmake.png)
-->

<img src="docs/images/fpm-cmake.png" alt="fpm-cmake" width="230">

# fpm-cmake

An [fpm](https://fortran-lang.org) plugin that generates a standalone
`CMakeLists.txt` from any Fortran Package Manager (`fpm`) project.

`fpm-cmake` uses `fpm` itself to parse `fpm.toml`, resolve transitive
package dependencies, and map Fortran, C, C++, and `fypp` sources into
native CMake targets.

## Features

- **Automatic Dependency Resolution:** Fetches and wires transitive `fpm`
  dependencies (`stdlib`, `test-drive`, etc.) as isolated static library
  targets (`<pkg>_lib`) with separate `Fortran_MODULE_DIRECTORY` paths.

- **Dev-Dependency Isolation:** Keeps `[dev-dependencies]` (such as
  `test-drive`) linked strictly to `[[test]]` executables without polluting
  library targets.

- **Mixed-Language Builds:** Automatically detects Fortran, C, and
  C++ sources (`project(... LANGUAGES Fortran C CXX)`), forwards custom
  `include-dir` paths, and sets `LINKER_LANGUAGE Fortran`.

- **Fypp Preprocessing:** Generates `add_custom_command()` rules for
  `.fypp` / `.fpp` files with package-specific macros and include paths.

- **CTest Integration:** Registers all `[[test]]` targets with CMake's
  `enable_testing()` and `add_test()`.

- **Profiles & Metapackages:** Translates `debug` / `release` profiles,
  compiler flags, linker flags, and metapackages (such as `openmp`).


## Installation

Build and install `fpm-cmake` directly with `fpm` (make sure
`~/.local/bin` is on your shell `PATH` if using the default install
directories):

```bash
git clone https://github.com/urbanjost/fpm-cmake.git
cd fpm-cmake
fpm install
```

Verify that `fpm` discovers the plugin:

```bash
fpm cmake --help
```

## Usage

Run `fpm cmake` inside any `fpm` project directory to generate `CMakeLists.txt`:

```bash
cd /path/to/my-fpm-project
fpm cmake
```

Then configure, build, and test with CMake as usual:

```bash
cmake -B build-cmake
cmake --build build-cmake -j
ctest --test-dir build-cmake --output-on-failure
```

### Command-Line Options

| Option | Description | Default |
| :--- | :--- | :--- |
| `-o, --output FILE` | Output CMake file path | `CMakeLists.txt` |
| `-C, --compiler NAME` | Fortran compiler (`$FPM_FC`, `$FC`, or `gfortran`) | `gfortran` |
| `--c-compiler NAME` | C compiler (`$FPM_CC` or `$CC`) | Auto-detected |
| `--cxx-compiler NAME` | C++ compiler (`$FPM_CXX` or `$CXX`) | Auto-detected |
| `-p, --profile NAME` | Build profile (`debug` or `release`) | `debug` |
| `--features LIST` | Comma-separated list of `fpm` features to activate | None |
| `--flag FLAGS` | Extra Fortran compiler flags | None |
| `--cflag FLAGS` | Extra C compiler flags | None |
| `--cxxflag FLAGS` | Extra C++ compiler flags | None |
| `--ldflag FLAGS` | Extra linker flags | None |
| `-v, --verbose` | Print verbose diagnostic output | Off |
| `--help` | Display help text and exit | Off |
| `--version` | Display version information and exit | Off |

## Running the Validation Suite

The `cases/` directory contains end-to-end integration tests covering
mixed C/Fortran builds, `fypp` preprocessing, Fortran submodules, OpenMP,
release profiles, and `stdlib` + `test-drive`:

```bash
# Run fast validation cases
SKIP_SLOW=1 bash scripts/cases.sh

# Run full validation suite (including stdlib + test-drive)
bash scripts/cases.sh
```

## License

MIT

### *Acknowledgments
          o John S. Urban
          o **Google Gemini** 

---
## FAQS

## how to pass parameters to the compiler when using cmake

You can pass parameters (compiler flags) in CMake either directly from
the *command line* or inside your *CMakeLists.txt* file.

### From the Command Line (Temporary / Build-Specific)

Pass flags when configuring your project using the *CMAKE_Fortran_FLAGS*
variable. This approach is ideal for one-off builds without modifying
your project files. 
```bash
    cmake -B build -DCMAKE_Fortran_COMPILER=gfortran -DCMAKE_Fortran_FLAGS="-O2 -Wall -fcheck=all"
```

You can also target specific build types like `Debug` or `Release`: 
```bash
    cmake -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_Fortran_FLAGS_DEBUG="-g -fbounds-check"
```
Using the CMake file you can provide nuanced options that apply only to
specific targets. See
the CMake documentation for details.


