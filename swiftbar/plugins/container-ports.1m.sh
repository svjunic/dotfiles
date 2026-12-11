#!/bin/bash
# <swiftbar.title>Container Ports</swiftbar.title>

export PATH="$PATH:/opt/podman/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin"

fake_dev_menu() {
    local processes pids pid listeners
    processes=$(/bin/ps -axww -o pid= -o command=) || return 1
    pids=$(printf '%s\n' "$processes" | /usr/bin/awk '
        $2 ~ /(^|\/)node$/ {
            pid = $1
            sub(/^[[:space:]]*[0-9]+[[:space:]]+[^[:space:]]+[[:space:]]+/, "")
            if ($0 ~ /^([^[:space:]]*\/)?fake-dev([[:space:]]|$)/ ||
                $0 ~ /^(.*\/)?bin\/fake-dev\.js([[:space:]]|$)/) print pid
        }
    ')
    [ -n "$pids" ] || return 0

    listeners=$(
        while IFS= read -r pid; do
            /usr/sbin/lsof -nP -a -p "$pid" -iTCP -sTCP:LISTEN -Fn
        done <<< "$pids" |
            /usr/bin/awk '/^n127\.0\.0\.1:[0-9]+$/ { sub(/^n127\.0\.0\.1:/, ""); print }' |
            /usr/bin/sort -nu
    )
    [ -n "$listeners" ] || return 0

    printf '%s\n' 'fake-dev | font=Helvetica-Bold'
    local port url
    while IFS= read -r port; do
        url="http://127.0.0.1:$port"
        printf '%s | href=%s\n' "$url" "$url"
    done <<< "$listeners"
    printf '%s\n' '---'
}

show_error() {
    printf '%s\n' '| sfimage=exclamationmark.triangle tooltip="Container Ports"' '---' "$1" '---'
    print_local_menu
    printf '%s\n' '今すぐ更新 | refresh=true'
}

print_local_menu() {
    fake_dev_menu || printf '%s\n' 'fake-dev のプロセス情報を取得できません' '---'
}

docker_containers() {
    local ids
    local -a container_ids
    ids=$(docker container ls --quiet) || return
    if [ -z "$ids" ]; then
        printf '[]\n'
        return
    fi
    IFS=$'\n' read -r -d '' -a container_ids <<< "$ids"
    docker container inspect "${container_ids[@]}"
}

if ! command -v podman >/dev/null && ! command -v docker >/dev/null; then
    show_error 'podman と docker のコマンドが見つかりません'
    exit 0
fi

podman_json=
docker_json=
if command -v podman >/dev/null; then
    podman_json=$(podman ps --filter status=running --format json) || podman_json=
fi
if command -v docker >/dev/null; then
    docker_json=$(docker_containers) || docker_json=
fi

if [ -z "$podman_json" ] && [ -z "$docker_json" ]; then
    show_error 'Podman / Docker のコンテナ情報を取得できません'
    exit 0
fi

if ! menu=$(/usr/bin/perl -MJSON::PP=decode_json -e '
    use utf8;
    binmode STDOUT, ":encoding(UTF-8)";

    sub read_containers {
        my ($fd) = @_;
        open my $input, "<&", $fd or die "Cannot read container data: $!";
        my $json = do { local $/; <$input> };
        return $json =~ /\S/ ? decode_json($json) : undef;
    }

    sub normalize_docker {
        my ($container) = @_;
        my $name = $container->{Name} // "";
        $name =~ s{^/}{};
        my $bindings = $container->{NetworkSettings}{Ports} // {};
        my @ports;
        for my $key (keys %{$bindings}) {
            my ($port, $protocol) = split m{/}, $key, 2;
            for my $binding (@{$bindings->{$key} // []}) {
                push @ports, {
                    host_port => $binding->{HostPort},
                    host_ip => $binding->{HostIp},
                    container_port => $port,
                    protocol => $protocol,
                };
            }
        }
        return {
            Names => [$name],
            Labels => $container->{Config}{Labels},
            Ports => \@ports,
        };
    }

    my $podman = read_containers(3);
    my $docker = read_containers(4);
    my %engines;
    $engines{Podman} = $podman if defined $podman;
    $engines{Docker} = [map { normalize_docker($_) }
        grep { $_->{State}{Running} } @{$docker}] if defined $docker;

    sub print_projects {
        my ($containers, $suffix) = @_;
        my %projects;
        for my $container (@{$containers}) {
            my $name = $container->{Names}[0] // substr($container->{Id} // "", 0, 12);
            my $labels = $container->{Labels} // {};
            my $project = $labels->{"com.docker.compose.project"}
                || $labels->{"io.podman.compose.project"} || "";
            my $server = $labels->{"com.docker.compose.service"} || $name;

            for my $mapping (@{$container->{Ports} // []}) {
                my $published = $mapping->{host_port} or next;
                my $internal = $mapping->{container_port};
                my $range = $mapping->{range} || 1;
                my $host = $mapping->{host_ip} // "";
                $host = "127.0.0.1" if $host eq "" || $host eq "0.0.0.0";
                $host = "::1" if $host eq "::";
                $host = "[$host]" if $host =~ /:/ && $host !~ /^\[/;

                for my $protocol (split /,/, $mapping->{protocol} || "tcp") {
                    for my $offset (0 .. $range - 1) {
                        my $port = $published + $offset;
                        my $target = $internal + $offset;
                        my $endpoint = "$host:$port";
                        my $line = "$endpoint/$protocol → $target";
                        if ($protocol eq "tcp") {
                            my $scheme = $target == 443 ? "https" : "http";
                            $line .= " | href=$scheme://$endpoint/";
                        }
                        $projects{$project}{$server}{$line} = $port;
                    }
                }
            }
        }

        my @projects = sort grep { length } keys %projects;
        push @projects, "" if exists $projects{""};
        for my $project (@projects) {
            my $heading = ($project || "単体コンテナ") . $suffix;
            print "$heading | font=Helvetica-Bold\n";
            for my $server (sort keys %{$projects{$project}}) {
                print "$server\n";
                my $ports = $projects{$project}{$server};
                my @lines = sort { $ports->{$a} <=> $ports->{$b} || $a cmp $b } keys %{$ports};
                print "--$_\n" for @lines;
            }
            print "---\n";
        }
        return scalar @projects;
    }

    my $project_count = 0;
    for my $engine (sort keys %engines) {
        my $suffix = keys(%engines) > 1 ? " ($engine)" : "";
        $project_count += print_projects($engines{$engine}, $suffix);
    }
    print "公開ポートはありません\n---\n" unless $project_count;
' 3<<< "$podman_json" 4<<< "$docker_json"); then
    show_error 'コンテナのポート情報を解析できません'
    exit 0
fi

icon_path="${BASH_SOURCE[0]%/*}/.data/container-ports/podman-box@2x.png"
if icon=$(/usr/bin/base64 < "$icon_path") && [ -n "$icon" ]; then
    printf '| image=%s width=18 height=18 tooltip="Container Ports"\n' "$icon"
else
    printf '%s\n' '| sfimage=shippingbox tooltip="Container Ports"'
fi
printf '%s\n' '---' "$menu"
print_local_menu
printf '%s\n' '今すぐ更新 | refresh=true'
