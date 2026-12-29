//! Runs the test server on fixed ports, for trying the app without a Telegram account.
#![expect(clippy::unwrap_used, clippy::expect_used, clippy::print_stdout, reason = "a test tool")]
#[expect(dead_code, reason = "shared with the tests")]
#[path = "../tests/support/mod.rs"]
mod support;

#[tokio::main]
async fn main() {
    let host = std::env::args().nth(1).unwrap_or_else(|| "10.0.2.2".into());
    let server = support::Server::start("0.0.0.0", 4402, 4404).await;
    match std::env::args().nth(2).as_deref() {
        // Goes on with a phone that signed in before the server was restarted.
        Some("signed-in") => server.state().signed_in = true,
        Some("two-step") => {
            let mut state = server.state();
            state.needs_password = true;
            state.wrong_passwords_left = 1;
        }
        _ => {}
    }
    println!("{}", server.session(&host));
    std::future::pending::<()>().await;
}
