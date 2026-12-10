package br.gov.serpro.rtc.api.regimeregular;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.http.MediaType.APPLICATION_JSON_VALUE;

import java.net.URI;
import java.time.Duration;
import java.util.regex.Pattern;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.restclient.RestTemplateBuilder;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.client.HttpStatusCodeException;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.util.UriComponentsBuilder;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.extern.slf4j.Slf4j;

/**
 * Repasse (uso interno da empresa) para a API do regime regular da Receita Federal
 * ({@code calculadora-rtc-regime-regular}), usado pela tela no "Comparar com outro regime".
 *
 * <p>A API do regime regular roda ao lado desta, em outra porta ({@code regime-regular.url}),
 * e não precisa ser exposta na rede: a tela só fala com esta aplicação. O corpo e a resposta
 * passam sem alteração; esta classe não calcula nada.
 */
@Slf4j
@RestController
@RequestMapping("calculadora/regime-regular")
@Tag(name = "Regime Regular (uso interno)")
public class RegimeRegularController {

    private static final Pattern SIGLA_UF = Pattern.compile("[A-Z]{2}");
    private static final Pattern NCM = Pattern.compile("\\d{8}");
    private static final Pattern DATA = Pattern.compile("\\d{4}-\\d{2}-\\d{2}");

    private final RestTemplate restTemplate;
    private final String urlBase;

    public RegimeRegularController(RestTemplateBuilder restTemplateBuilder,
            @Value("${regime-regular.url:http://localhost:8083/api}") String urlBase,
            @Value("${regime-regular.connect-timeout:3s}") Duration connectTimeout,
            @Value("${regime-regular.read-timeout:30s}") Duration readTimeout) {
        this.restTemplate = restTemplateBuilder.connectTimeout(connectTimeout).readTimeout(readTimeout).build();
        this.urlBase = urlBase.replaceAll("/+$", "");
    }

    @Operation(summary = "Calcular a operação pelo regime regular (repasse para POST /calculadora/observabilidade/regime-geral)")
    @PostMapping(value = "calculo", consumes = APPLICATION_JSON_VALUE, produces = APPLICATION_JSON_VALUE)
    public ResponseEntity<?> calcular(@RequestBody String operacao) {
        return encaminhar(HttpMethod.POST, uri("/calculadora/observabilidade/regime-geral").build().toUri(), operacao);
    }

    @Operation(summary = "Listar as UFs (repasse para GET /calculadora/dados-abertos/ufs)")
    @GetMapping(value = "ufs", produces = APPLICATION_JSON_VALUE)
    public ResponseEntity<?> listarUfs() {
        return encaminhar(HttpMethod.GET, uri("/calculadora/dados-abertos/ufs").build().toUri(), null);
    }

    @Operation(summary = "Listar os municípios de uma UF (repasse para GET /calculadora/dados-abertos/ufs/municipios)")
    @GetMapping(value = "ufs/municipios", produces = APPLICATION_JSON_VALUE)
    public ResponseEntity<?> listarMunicipios(
            @Parameter(description = "Sigla da UF", example = "SP") @RequestParam String siglaUf) {
        if (!SIGLA_UF.matcher(siglaUf).matches()) {
            ProblemDetail problema = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST,
                    "siglaUf deve ter duas letras maiúsculas, como SP.");
            problema.setTitle("Sigla da UF inválida");
            return ResponseEntity.badRequest().body(problema);
        }
        URI destino = uri("/calculadora/dados-abertos/ufs/municipios").queryParam("siglaUf", siglaUf).build().toUri();
        return encaminhar(HttpMethod.GET, destino, null);
    }

    @Operation(summary = "Consultar uma NCM, com a incidência do Imposto Seletivo (repasse para GET /calculadora/dados-abertos/ncm)")
    @GetMapping(value = "ncm", produces = APPLICATION_JSON_VALUE)
    public ResponseEntity<?> consultarNcm(
            @Parameter(description = "NCM com 8 dígitos", example = "22030000") @RequestParam String ncm,
            @Parameter(description = "Data do fato gerador (AAAA-MM-DD)", example = "2027-01-01") @RequestParam String data) {
        if (!NCM.matcher(ncm).matches() || !DATA.matcher(data).matches()) {
            ProblemDetail problema = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST,
                    "ncm deve ter 8 dígitos e data deve estar no formato AAAA-MM-DD.");
            problema.setTitle("Parâmetros inválidos");
            return ResponseEntity.badRequest().body(problema);
        }
        URI destino = uri("/calculadora/dados-abertos/ncm").queryParam("ncm", ncm).queryParam("data", data)
                .build().toUri();
        return encaminhar(HttpMethod.GET, destino, null);
    }

    private UriComponentsBuilder uri(String caminho) {
        return UriComponentsBuilder.fromUriString(urlBase + caminho);
    }

    private ResponseEntity<?> encaminhar(HttpMethod metodo, URI destino, String corpo) {
        HttpHeaders cabecalhos = new HttpHeaders();
        cabecalhos.setAccept(java.util.List.of(APPLICATION_JSON));
        if (corpo != null) {
            cabecalhos.setContentType(APPLICATION_JSON);
        }
        try {
            ResponseEntity<String> resposta = restTemplate.exchange(destino, metodo, new HttpEntity<>(corpo, cabecalhos),
                    String.class);
            return ResponseEntity.status(resposta.getStatusCode()).contentType(APPLICATION_JSON).body(resposta.getBody());
        } catch (HttpStatusCodeException e) {
            // Erros da API do regime regular (400, 422...) passam como vieram, para a tela mostrar o detalhe.
            return ResponseEntity.status(e.getStatusCode()).contentType(APPLICATION_JSON)
                    .body(e.getResponseBodyAsString());
        } catch (ResourceAccessException e) {
            log.warn("API do regime regular indisponível em {}: {}", urlBase, e.getMessage());
            ProblemDetail problema = ProblemDetail.forStatusAndDetail(HttpStatus.SERVICE_UNAVAILABLE,
                    "A API do regime regular não respondeu. Verifique se ela está em execução.");
            problema.setTitle("Regime regular indisponível");
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE).body(problema);
        }
    }
}
