/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

/*
 * Preloaded with LD_PRELOAD, this logs the mangled type of every C++
 * exception that the program throws to stderr, as "throw: <type>", and then
 * throws it as usual.  It shows which exceptions a run throws even when the
 * program catches them all.
 */

#include <dlfcn.h>

#include <cstdio>
#include <typeinfo>

namespace
{
using CxaThrow = void (*)(void*, void*, void (*)(void*));
}

extern "C" [[noreturn]] void __cxa_throw(void* pObject, void* pType, void (*pDestructor)(void*))
{
    static const auto pReal = reinterpret_cast<CxaThrow>(dlsym(RTLD_NEXT, "__cxa_throw"));
    std::fprintf(stderr, "throw: %s\n", static_cast<const std::type_info*>(pType)->name());
    pReal(pObject, pType, pDestructor);
    __builtin_unreachable();
}
