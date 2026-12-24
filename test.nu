#!/usr/bin/env -S nu -n

use ../index/test.nu

# Run test suite for image
def main [] {
    test "ftps" --smoke
}
