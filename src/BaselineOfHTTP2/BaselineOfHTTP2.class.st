"
I load HTTP/2 for Pharo.

	Metacello new
		githubUser: 'Gabriel-Darbord' project: 'pharo-http2' commitish: 'main' path: 'src';
		baseline: 'HTTP2';
		load

That loads the client and the server, without tests. My other groups are loaded by name, with load: 'hpack' for example:

- hpack: the compression of headers alone;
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
				package: 'HTTP2-HPACK-Tests' with: [ spec requires: #( 'HTTP2-HPACK' ) ];
				package: 'HTTP2-Checks' with: [ spec requires: #( 'HTTP2-HPACK' ) ];
				group: 'default' with: #( 'hpack' );
				group: 'hpack' with: #( 'HTTP2-HPACK' );
				group: 'tests' with: #( 'default' 'HTTP2-HPACK-Tests' );
				group: 'checks' with: #( 'default' 'HTTP2-Checks' );
				group: 'all' with: #( 'default' 'tests' 'checks' ) ]
]
