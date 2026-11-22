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

#scope_file

#import "Basic";
