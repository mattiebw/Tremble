#placeholder Tests;

Test :: #type () -> bool;

Test_Info :: struct
{
    name: string;
    test: Test;
}

run_tests :: ()
{
    for Tests
    {
        log_test("Running test: %", it.name);
        success := it.test();
        if !success
            log_test_error_box("Test failed: %", it.name);
    }
}

test_test :: () -> bool
{
    #import "Random";
    return random_get_zero_to_one_new() > 0.5;
} @Test

LOG_SECTION_TEST := Log_Section.{name = "Test"};

log_test           :: #bake_arguments tremble_log(section = *LOG_SECTION_TEST);
log_test_box       :: #bake_arguments tremble_log_box(section = *LOG_SECTION_TEST);
log_test_error     :: #bake_arguments tremble_log_error(section = *LOG_SECTION_TEST);
log_test_error_box :: #bake_arguments tremble_log_error_box(section = *LOG_SECTION_TEST);

#scope_file
