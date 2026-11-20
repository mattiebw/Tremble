run_tests :: ()
{

}

test_test :: () -> bool @Test
{
    #import "Random";
    return random_get_zero_to_one_new() > 0.5;
}

LOG_SECTION_TEST := Log_Section.{name = "Test"};

log_test           :: #bake_arguments tremble_log(section = *LOG_SECTION_TEST);
log_test_box       :: #bake_arguments tremble_log_box(section = *LOG_SECTION_TEST);
log_test_error     :: #bake_arguments tremble_log_error(section = *LOG_SECTION_TEST);
log_test_error_box :: #bake_arguments tremble_log_error_box(section = *LOG_SECTION_TEST);

#scope_file
