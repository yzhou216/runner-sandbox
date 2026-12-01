/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

/*
 * Writes OSQLParser::TokenIDToStr for every token number below 4096 and for
 * the edges of the signed and unsigned 32-bit ranges to the file that
 * TOKENID_DUMP names, one "number<TAB>string" line each.  Comparing the files
 * of two builds shows whether a change altered any result.
 */

#include <cppunit/TestAssert.h>
#include <cppunit/TestFixture.h>
#include <cppunit/extensions/HelperMacros.h>

#include <connectivity/sqlparse.hxx>

#include <cstdlib>
#include <fstream>
#include <numeric>
#include <vector>

namespace
{
class TokenIDToStrDump : public CppUnit::TestFixture
{
public:
    void testDump();

    CPPUNIT_TEST_SUITE(TokenIDToStrDump);
    CPPUNIT_TEST(testDump);
    CPPUNIT_TEST_SUITE_END();
};

void TokenIDToStrDump::testDump()
{
    const char* pPath = std::getenv("TOKENID_DUMP");
    CPPUNIT_ASSERT_MESSAGE("TOKENID_DUMP is not set", pPath != nullptr);
    std::ofstream aOut(pPath);
    CPPUNIT_ASSERT_MESSAGE("TOKENID_DUMP cannot be opened", aOut.good());

    std::vector<sal_uInt32> aIDs(4096);
    std::iota(aIDs.begin(), aIDs.end(), 0);
    for (sal_uInt32 n : { 0x7ffffffeU, 0x7fffffffU, 0x80000000U, 0x80000001U, 0xfffffffeU,
                          0xffffffffU })
        aIDs.push_back(n);

    bool bSelect = false;
    for (sal_uInt32 nID : aIDs)
    {
        const OString aStr = connectivity::OSQLParser::TokenIDToStr(nID);
        bSelect = bSelect || aStr == "SELECT";
        aOut << nID << '\t' << aStr.getStr() << '\n';
    }
    aOut.close();
    CPPUNIT_ASSERT_MESSAGE("TOKENID_DUMP cannot be written", aOut.good());
    CPPUNIT_ASSERT_MESSAGE("No token number maps to SELECT", bSelect);
}

CPPUNIT_TEST_SUITE_REGISTRATION(TokenIDToStrDump);
}
