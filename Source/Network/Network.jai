init_network :: () -> bool
{
    if !init_steam()
        return false;

    log_network("Network initialized successfully.");
    return true;
}

shutdown_network :: ()
{
    shutdown_steam();
}

LOG_SECTION_NETWORK := Log_Section.{name = "Network"};

log_network           :: #bake_arguments tremble_log(section = *LOG_SECTION_NETWORK);
log_network_box       :: #bake_arguments tremble_log_box(section = *LOG_SECTION_NETWORK);
log_network_error     :: #bake_arguments tremble_log_error(section = *LOG_SECTION_NETWORK);
log_network_error_box :: #bake_arguments tremble_log_error_box(section = *LOG_SECTION_NETWORK);

#scope_file

#import "Basic";
