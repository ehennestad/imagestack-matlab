function timestamp = utcTimestamp(time)
%utcTimestamp Format a time as UTC text, like 2026-12-25T08:15:00Z.
%
%   timestamp = utcTimestamp() formats the current time.
%   timestamp = utcTimestamp(time) formats a datetime with a time zone.

    arguments
        time (1,1) datetime = datetime('now', 'TimeZone', 'UTC')
    end

    time.TimeZone = 'UTC';
    timestamp = char(time, "yyyy-MM-dd'T'HH:mm:ss'Z'");
end
