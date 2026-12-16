# 중계 서버 Docker 이미지 (집 NAS나 소형 클라우드 서버용)
# 빌드: docker build -t mypublictransit-relay .
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY src/MyPublicTransit.Relay/MyPublicTransit.Relay.csproj src/MyPublicTransit.Relay/
RUN dotnet restore src/MyPublicTransit.Relay/MyPublicTransit.Relay.csproj
COPY src/ src/
RUN dotnet publish src/MyPublicTransit.Relay/MyPublicTransit.Relay.csproj -c Release -o /app --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
ENV ASPNETCORE_HTTP_PORTS=8080 \
    TZ=Asia/Seoul
EXPOSE 8080
USER $APP_UID
ENTRYPOINT ["dotnet", "MyPublicTransit.Relay.dll"]
