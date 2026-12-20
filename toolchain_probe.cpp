#include <Windows.h>

#include <fmt/format.h>
#include <png.h>
#include <zlib.h>

#include <atomic>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <mutex>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace fs = std::filesystem;

namespace {

std::string compiler_name()
{
#if defined(__clang__) && defined(_MSC_VER)
    return "Clang-CL " +
           std::to_string(__clang_major__) + "." +
           std::to_string(__clang_minor__) + "." +
           std::to_string(__clang_patchlevel__) +
           " with MSVC compatibility";
#elif defined(__clang__)
    return "Clang " +
           std::to_string(__clang_major__) + "." +
           std::to_string(__clang_minor__) + "." +
           std::to_string(__clang_patchlevel__);
#elif defined(_MSC_VER)
    return "MSVC " + std::to_string(_MSC_VER);
#elif defined(__GNUC__)
    return "GCC " +
           std::to_string(__GNUC__) + "." +
           std::to_string(__GNUC_MINOR__) + "." +
           std::to_string(__GNUC_PATCHLEVEL__);
#else
    return "Unknown compiler";
#endif
}

std::string standard_library_name()
{
#if defined(_LIBCPP_VERSION)
    return "LLVM libc++ " + std::to_string(_LIBCPP_VERSION);
#elif defined(__GLIBCXX__)
    return "GNU libstdc++ (__GLIBCXX__=" +
           std::to_string(__GLIBCXX__) + ")";
#elif defined(_MSVC_STL_VERSION)
    return "Microsoft STL " + std::to_string(_MSVC_STL_VERSION);
#elif defined(_CPPLIB_VER)
    return "Microsoft STL (_CPPLIB_VER=" +
           std::to_string(_CPPLIB_VER) + ")";
#else
    return "Unknown standard library";
#endif
}

std::string target_environment()
{
#if defined(__MINGW64__)
    return "MinGW-w64 64-bit GNU environment";
#elif defined(__MINGW32__)
    return "MinGW-w64 32-bit GNU environment";
#elif defined(_MSC_VER)
    return "Microsoft ABI environment";
#else
    return "Unknown target environment";
#endif
}

bool is_module_loaded(const wchar_t* module_name)
{
    return GetModuleHandleW(module_name) != nullptr;
}

void print_module(const wchar_t* module_name)
{
    std::wcout << L"  "
               << std::left << std::setw(24)
               << module_name
               << L": "
               << (is_module_loaded(module_name) ? L"loaded" : L"not loaded")
               << L'\n';
}

void test_threads()
{
    constexpr int thread_count = 4;
    constexpr int iterations_per_thread = 100'000;

    std::atomic<long long> atomic_counter{0};
    long long mutex_counter = 0;
    std::mutex counter_mutex;

    std::vector<std::thread> threads;
    threads.reserve(thread_count);

    for (int i = 0; i < thread_count; ++i) {
        threads.emplace_back([&] {
            for (int n = 0; n < iterations_per_thread; ++n) {
                atomic_counter.fetch_add(1, std::memory_order_relaxed);

                std::lock_guard lock(counter_mutex);
                ++mutex_counter;
            }
        });
    }

    for (auto& thread : threads) {
        thread.join();
    }

    const long long expected =
        static_cast<long long>(thread_count) * iterations_per_thread;

    if (atomic_counter != expected || mutex_counter != expected) {
        throw std::runtime_error("Thread counter test failed");
    }

    std::cout << "Thread test: passed, counter = "
              << atomic_counter.load() << '\n';
}

void test_filesystem()
{
    const fs::path directory =
        fs::temp_directory_path() / "cpp-toolchain-probe";

    const fs::path file = directory / "utf8-test.txt";

    fs::create_directories(directory);

    {
        std::ofstream output(file, std::ios::binary);
        if (!output) {
            throw std::runtime_error("Unable to create test file");
        }

        output << "Hello from C++20\n";
        output << "UTF-8: 中文测试\n";
    } // output 在这里关闭

    std::string contents;

    {
        std::ifstream input(file, std::ios::binary);
        if (!input) {
            throw std::runtime_error("Unable to reopen test file");
        }

        contents.assign(
            std::istreambuf_iterator<char>(input),
            std::istreambuf_iterator<char>());
    } // input 在这里关闭

    if (contents.find("中文测试") == std::string::npos) {
        throw std::runtime_error("UTF-8 file content test failed");
    }

    std::cout << "Filesystem test: passed\n";
    std::cout << "Temporary file: " << file.string() << '\n';

    std::error_code error;
    fs::remove_all(directory, error);

    if (error) {
        std::cerr
            << "Warning: unable to remove temporary directory: "
            << error.message()
            << '\n';
    }
}

void test_exception()
{
    try {
        throw std::runtime_error("expected test exception");
    }
    catch (const std::exception& error) {
        std::cout << "Exception test: passed: "
                  << error.what() << '\n';
    }
}

} // namespace

int main()
{
    try {
        SetConsoleOutputCP(CP_UTF8);

        std::cout << "=== C++ Toolchain Probe ===\n\n";

        std::cout << "vcpkg zlib:       " << zlibVersion() << '\n';
        std::cout << "vcpkg libpng:     "
                  << png_get_libpng_ver(nullptr) << '\n';
        std::cout << "vcpkg fmt:        "
                  << fmt::format("{}.{}.{}",
                                 FMT_VERSION / 10000,
                                 (FMT_VERSION % 10000) / 100,
                                 FMT_VERSION % 100)
                  << '\n';

        std::cout << "Compiler:         " << compiler_name() << '\n';
        std::cout << "Standard library: " << standard_library_name() << '\n';
        std::cout << "Target:           " << target_environment() << '\n';
        std::cout << "__cplusplus:      " << __cplusplus << '\n';
        std::cout << "Pointer size:     " << sizeof(void*) * 8 << " bits\n";

#if defined(_WIN32)
        std::cout << "_WIN32:           defined\n";
#endif

#if defined(_WIN64)
        std::cout << "_WIN64:           defined\n";
#endif

#if defined(__MINGW64_VERSION_MAJOR)
        std::cout << "MinGW-w64:        "
                  << __MINGW64_VERSION_MAJOR << '.'
                  << __MINGW64_VERSION_MINOR << '\n';
#endif

#if defined(_MSC_VER)
        std::cout << "_MSC_VER:         " << _MSC_VER << '\n';
#endif

        std::cout << "\nLoaded runtime modules:\n";

        print_module(L"ucrtbase.dll");
        print_module(L"msvcrt.dll");
        print_module(L"vcruntime140.dll");
        print_module(L"vcruntime140_1.dll");
        print_module(L"msvcp140.dll");
        print_module(L"libstdc++-6.dll");
        print_module(L"libgcc_s_seh-1.dll");
        print_module(L"libwinpthread-1.dll");
        print_module(L"libmcfgthread-1.dll");

        std::cout << '\n';

        test_threads();
        test_filesystem();
        test_exception();

        std::cout << "\nAll tests passed.\n";
        return 0;
    }
    catch (const std::exception& error) {
        std::cerr << "\nTest failed: " << error.what() << '\n';
        return 1;
    }
}
