"
I load HTTP/2 for Pharo.

	Metacello new
		githubUser: 'Gabriel-Darbord' project: 'pharo-http2' commitish: 'main' path: 'src';
		baseline: 'HTTP2';
		load

That loads the client and the server, without tests. My other groups are loaded by name, with load: 'hpack' for example:

- hpack: the compression of headers alone;
- TLS: connections with TLS over OpenSSL alone, for a program that speaks another protocol than HTTP/2;
- tests: the default group with its tests;
- checks: the default group with the classes that the scripts in checks/ run;
- all: everything.
"
Class {
	#name : 'BaselineOfHTTP2',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfHTTP2',
	#package : 'BaselineOfHTTP2'
}

{ #category : 'baselines' }
BaselineOfHTTP2 >> baseline: spec [

	<baseline>
	spec for: #common do: [
			spec
				package: 'HTTP2-HPACK';
				package: 'HTTP2-Transport';
				package: 'HTTP2-TLS' with: [ spec requires: #( 'HTTP2-Transport' ) ];
				package: 'HTTP2-Core' with: [ spec requires: #( 'HTTP2-HPACK' 'HTTP2-Transport' ) ];
				package: 'HTTP2-Client' with: [ spec requires: #( 'HTTP2-Core' 'HTTP2-TLS' ) ];
				package: 'HTTP2-Server' with: [ spec requires: #( 'HTTP2-Core' 'HTTP2-TLS' ) ];
				package: 'HTTP2-Tools' with: [ spec requires: #( 'HTTP2-Client' 'HTTP2-Server' ) ];
				package: 'HTTP2-HPACK-Tests' with: [ spec requires: #( 'HTTP2-HPACK' ) ];
				package: 'HTTP2-Tests' with: [ spec requires: #( 'HTTP2-Tools' ) ];
				package: 'HTTP2-Checks' with: [ spec requires: #( 'HTTP2-Client' 'HTTP2-Server' ) ];
				group: 'default' with: #( 'client' 'server' 'HTTP2-Tools' );
				group: 'hpack' with: #( 'HTTP2-HPACK' );
				group: 'TLS' with: #( 'HTTP2-TLS' );
				group: 'client' with: #( 'HTTP2-Client' );
				group: 'server' with: #( 'HTTP2-Server' );
				group: 'tests' with: #( 'default' 'HTTP2-HPACK-Tests' 'HTTP2-Tests' );
				group: 'checks' with: #( 'default' 'HTTP2-Checks' );
				group: 'all' with: #( 'default' 'tests' 'checks' ) ]
]
